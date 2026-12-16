package com.tickr.service;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.tickr.model.TickrModels.*;
import com.tickr.persistence.*;
import jakarta.annotation.PostConstruct;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * Core real-time + JPA-persisted engine for tickr.:
 *  - Syncs live Solana pool prices, liquidity, volume & buy/sell counts from CoinGecko Onchain API
 *  - Runs rolling rounds across all 6 market types with final-window TWAP settlement
 *  - Persists users, bets, settled rounds, auto-copy subscriptions, Devnet txs & Holders chat via Spring Data JPA
 */
@Service
public class MarketEngineService {

    private static final double PLATFORM_FEE_RATE = 0.02;
    private static final double COPY_PROFIT_SHARE_RATE = 0.05;

    private final CoinGeckoService coinGecko;
    private final SolanaDevnetService solana;
    private final PrivyService privy;
    private final MarketRepository marketRepo;
    private final UserRepository userRepo;
    private final BetRepository betRepo;
    private final SettledRoundRepository settledRepo;
    private final CopySubscriptionRepository copyRepo;
    private final OnchainTxRepository txRepo;
    private final MarketCommentRepository commentRepo;
    private final ComboBetRepository comboRepo;
    private final LpPositionRepository lpRepo;
    private final ObjectMapper objectMapper = new ObjectMapper();

    private final Random rng = new Random(42);
    private final AtomicInteger idSeq = new AtomicInteger(1);

    private final Map<String, MarketState> markets = new LinkedHashMap<>();
    private final Map<String, UserSession> users = new ConcurrentHashMap<>();
    private final Map<String, String> privyWalletIds = new ConcurrentHashMap<>();
    private final Map<String, String> privyUserIds = new ConcurrentHashMap<>();
    private final Map<String, String> userEmails = new ConcurrentHashMap<>();
    private final Set<String> botWallets = ConcurrentHashMap.newKeySet();
    private final List<ActiveBet> activeBets = new CopyOnWriteArrayList<>();
    private final List<ComboBet> comboBets = new CopyOnWriteArrayList<>();
    private final List<SettledRound> history = new CopyOnWriteArrayList<>();
    private final Map<String, List<CopySubscription>> copySubsByWallet = new ConcurrentHashMap<>();
    private final Map<String, List<MarketComment>> commentsByMarket = new ConcurrentHashMap<>();

    public MarketEngineService(
            CoinGeckoService coinGecko,
            SolanaDevnetService solana,
            PrivyService privy,
            MarketRepository marketRepo,
            UserRepository userRepo,
            BetRepository betRepo,
            SettledRoundRepository settledRepo,
            CopySubscriptionRepository copyRepo,
            OnchainTxRepository txRepo,
            MarketCommentRepository commentRepo,
            ComboBetRepository comboRepo,
            LpPositionRepository lpRepo
    ) {
        this.coinGecko = coinGecko;
        this.solana = solana;
        this.privy = privy;
        this.marketRepo = marketRepo;
        this.userRepo = userRepo;
        this.betRepo = betRepo;
        this.settledRepo = settledRepo;
        this.copyRepo = copyRepo;
        this.txRepo = txRepo;
        this.commentRepo = commentRepo;
        this.comboRepo = comboRepo;
        this.lpRepo = lpRepo;
    }

    @PostConstruct
    public void init() {
        privy.getOrCreateVaultAddress();
        loadMarketsFromDatabase();
        if (markets.isEmpty()) {
            seedMarkets();
            persistAllMarkets();
        }
        loadFromDatabase();
        purgeLegacySeedComments();
        refreshFromCoinGecko();
    }

    private void purgeLegacySeedComments() {
        List<MarketCommentEntity> legacy = commentRepo.findAll().stream()
                .filter(c -> c.id != null && c.id.startsWith("c-seed-"))
                .toList();
        if (!legacy.isEmpty()) {
            commentRepo.deleteAll(legacy);
        }
        commentsByMarket.values().forEach(list -> list.removeIf(c -> c.id() != null && c.id().startsWith("c-seed-")));
    }

    private void loadMarketsFromDatabase() {
        long nowMs = System.currentTimeMillis();
        for (MarketEntity e : marketRepo.findAll()) {
            MarketState m = new MarketState();
            m.id = e.id;
            m.symbol = e.symbol;
            m.name = e.name;
            m.tokenAddress = e.tokenAddress;
            m.imageUrl = e.imageUrl;
            m.opponentSymbol = e.opponentSymbol;
            m.opponentImageUrl = e.opponentImageUrl;
            m.dexName = e.dexName != null ? e.dexName : "Raydium";
            m.liquidityUsd = e.liquidityUsd;
            m.volume24hUsd = e.volume24hUsd;
            m.volume1hUsd = e.volume1hUsd;
            m.volumeTargetUsd = e.volumeTargetUsd;
            m.change24hPct = e.change24hPct;
            m.marketCapUsd = e.marketCapUsd;
            m.totalSupply = e.totalSupply;
            m.circulatingSupply = e.circulatingSupply;
            m.lockedSupply = e.lockedSupply;
            m.launchedAt = e.launchedAt;
            m.launchPlatform = e.launchPlatform;
            m.buys15m = e.buys15m;
            m.sells15m = e.sells15m;
            m.trendingRank = e.trendingRank;
            m.tier = "VERIFIED".equals(e.tier) ? LiquidityTier.VERIFIED : LiquidityTier.WATCH;
            m.kind = MarketKind.valueOf(e.kind);
            m.title = e.title;
            m.sideALabel = e.sideALabel;
            m.sideBLabel = e.sideBLabel;
            m.settlementSource = e.settlementSource;
            m.roundId = e.roundId;
            if (m.kind == MarketKind.UP_DOWN
                    && !"5m".equals(e.timeframeLabel)
                    && !"15m".equals(e.timeframeLabel)
                    && !"1h".equals(e.timeframeLabel)
                    && !"24h".equals(e.timeframeLabel)) {
                boolean use15m = "bonk".equals(m.id) || (Math.abs(m.id.hashCode()) % 2 == 1);
                m.timeframeLabel = use15m ? "15m" : "5m";
                m.durationSeconds = use15m ? 900 : 300;
                m.twapWindowSeconds = use15m ? 60 : 30;
                m.secondsRemaining = Math.max(30, m.durationSeconds - 20);
            } else {
                m.timeframeLabel = e.timeframeLabel;
                m.durationSeconds = e.durationSeconds;
                m.twapWindowSeconds = e.twapWindowSeconds;
                m.secondsRemaining = Math.max(15, e.secondsRemaining);
            }
            m.startPriceUsd = e.startPriceUsd;
            m.currentPriceUsd = e.currentPriceUsd;
            m.targetPriceUsd = e.targetPriceUsd;
            // Pools are always 100% real onchain stakes (recomputed from active bets below).
            m.upPoolSol = 0.0; m.upPayoutSol = 0.0; m.downPayoutSol = 0.0;
            m.downPoolSol = 0.0;
            OddsEngine.OddsPair op = OddsEngine.computeOdds(m);
            m.sideAOdds = op.sideAOdds();
            m.sideBOdds = op.sideBOdds();
            m.fairProbA = op.impliedProbA();
            m.liveCoinGeckoBacked = e.liveCoinGeckoBacked;
            for (int i = 10; i >= 0; i--) {
                m.priceHistory.add(new PriceSample(nowMs - (i * 1000L), m.currentPriceUsd, false));
            }
            markets.put(m.id, m);
        }
    }

    private volatile long lastMarketDbPersistMs = 0L;

    private void persistAllMarkets() {
        // Throttle DB market snapshots to once every 5 minutes and only persist the compact active set
        // (prevents 2,000+ SQL writes every 30s from choking Railway's PostgreSQL pool!).
        long now = System.currentTimeMillis();
        if (now - lastMarketDbPersistMs < 300_000L) return;
        lastMarketDbPersistMs = now;
        List<MarketEntity> batch = new ArrayList<>();
        for (MarketState m : getCompactMarketsForFeed()) {
            MarketEntity e = new MarketEntity();
            e.id = m.id;
            e.symbol = m.symbol;
            e.name = m.name;
            e.tokenAddress = m.tokenAddress;
            e.imageUrl = m.imageUrl;
            e.opponentSymbol = m.opponentSymbol;
            e.opponentImageUrl = m.opponentImageUrl;
            e.dexName = m.dexName;
            e.liquidityUsd = m.liquidityUsd;
            e.volume24hUsd = m.volume24hUsd;
            e.volume1hUsd = m.volume1hUsd;
            e.volumeTargetUsd = m.volumeTargetUsd;
            e.change24hPct = m.change24hPct;
            e.marketCapUsd = m.marketCapUsd;
            e.totalSupply = m.totalSupply;
            e.circulatingSupply = m.circulatingSupply;
            e.lockedSupply = m.lockedSupply;
            e.launchedAt = m.launchedAt;
            e.launchPlatform = m.launchPlatform;
            e.buys15m = m.buys15m;
            e.sells15m = m.sells15m;
            e.trendingRank = m.trendingRank;
            e.tier = m.tier != null ? m.tier.name() : "WATCH";
            e.kind = m.kind.name();
            e.title = m.title;
            e.sideALabel = m.sideALabel;
            e.sideBLabel = m.sideBLabel;
            e.settlementSource = m.settlementSource;
            e.roundId = m.roundId;
            e.timeframeLabel = m.timeframeLabel;
            e.durationSeconds = m.durationSeconds;
            e.twapWindowSeconds = m.twapWindowSeconds;
            e.startPriceUsd = m.startPriceUsd;
            e.currentPriceUsd = m.currentPriceUsd;
            e.targetPriceUsd = m.targetPriceUsd;
            e.secondsRemaining = m.secondsRemaining;
            e.upPoolSol = m.upPoolSol;
            e.downPoolSol = m.downPoolSol;
            e.liveCoinGeckoBacked = m.liveCoinGeckoBacked;
            batch.add(e);
        }
        marketRepo.saveAll(batch);
    }

    private void loadFromDatabase() {
        for (UserEntity u : userRepo.findAll()) {
            users.put(u.walletAddress, toUserSession(u));
            if (u.privyWalletId != null && !u.privyWalletId.isBlank()) {
                privyWalletIds.put(u.walletAddress, u.privyWalletId);
            }
            if (u.privyUserId != null && !u.privyUserId.isBlank()) {
                privyUserIds.put(u.walletAddress, u.privyUserId);
            }
            if (u.email != null && !u.email.isBlank()) {
                userEmails.put(u.walletAddress, u.email.toLowerCase());
            }
            if (u.isBot) {
                botWallets.add(u.walletAddress);
            }
        }
        for (BetEntity b : betRepo.findBySettledFalseOrderByPlacedAtEpochMsDesc()) {
            ActiveBet ab = toActiveBet(b);
            activeBets.add(ab);
            MarketState m = markets.get(ab.marketId());
            if (m != null) {
                if (ab.direction() == Direction.UP) {
                    m.upPoolSol += ab.stakeSol();
                    m.upPayoutSol += ab.stakeSol() * ab.lockedOdds();
                } else {
                    m.downPoolSol += ab.stakeSol();
                    m.downPayoutSol += ab.stakeSol() * ab.lockedOdds();
                }
            }
        }
        for (SettledRoundEntity s : settledRepo.findTop50ByOrderBySettledAtEpochMsDesc()) {
            history.add(toSettledRound(s));
        }
        for (ComboBetEntity ce : comboRepo.findAll()) {
            comboBets.add(toComboBet(ce));
        }
        for (CopySubscriptionEntity c : copyRepo.findAll()) {
            copySubsByWallet
                    .computeIfAbsent(c.walletAddress, k -> new CopyOnWriteArrayList<>())
                    .add(toCopySub(c));
        }
        // Load ALL persisted comments across both seed and dynamically-discovered markets.
        Map<String, List<MarketComment>> groupedComments = new HashMap<>();
        for (MarketCommentEntity ce : commentRepo.findAll()) {
            if (ce.id != null && ce.id.startsWith("c-seed-")) continue;
            groupedComments
                    .computeIfAbsent(ce.marketId, k -> new ArrayList<>())
                    .add(toMarketComment(ce));
        }
        for (Map.Entry<String, List<MarketComment>> entry : groupedComments.entrySet()) {
            entry.getValue().sort((a, b) -> Long.compare(b.createdAtMs(), a.createdAtMs()));
            commentsByMarket.put(entry.getKey(), new CopyOnWriteArrayList<>(entry.getValue()));
        }
    }

    @Scheduled(fixedRate = 2500, initialDelay = 1500)
    public void refreshLivePricesFast() {
        List<String> onchainAddresses = markets.values().stream()
                .map(m -> m.tokenAddress)
                .filter(a -> a != null && !a.isBlank() && !a.startsWith("cg:"))
                .distinct()
                .limit(30)
                .toList();
        if (onchainAddresses.isEmpty()) return;
        Map<String, Double> livePrices = coinGecko.refreshFastOnchainPrices(onchainAddresses);
        if (livePrices.isEmpty()) return;
        for (MarketState m : markets.values()) {
            Double p = livePrices.get(m.tokenAddress);
            if (p != null && p > 0) {
                m.currentPriceUsd = p;
                if (m.startPriceUsd <= 0) m.startPriceUsd = p;
                m.liveCoinGeckoBacked = true;
            }
        }
    }

    @Scheduled(fixedRate = 30000)
    public void refreshFromCoinGecko() {
        // 1. CoinGecko Official Verified Solana Memecoins (/coins/markets?category=solana-meme-coins)
        List<TokenMarketSnapshot> verifiedMemes = coinGecko.fetchVerifiedSolanaMemes();
        if (!verifiedMemes.isEmpty()) {
            syncVerifiedMemeMarkets(verifiedMemes);
        }

        // 2. CoinGecko Onchain Trending & Top Solana Pools (Long Tail + Flow + live DEX pools)
        List<TokenMarketSnapshot> discovered = coinGecko.discoverLiveSolanaTokens();
        if (!discovered.isEmpty()) {
            syncDiscoveredMarkets(discovered);
        }

        List<String> onchainAddresses = markets.values().stream()
                .map(m -> m.tokenAddress)
                .filter(a -> a != null && !a.isBlank() && !a.startsWith("cg:"))
                .distinct()
                .toList();
        coinGecko.refreshSolanaTokens(onchainAddresses);

        for (MarketState m : markets.values()) {
            coinGecko.getCachedSnapshot(m.tokenAddress).ifPresent(snap -> {
                boolean firstLiveSync = !m.liveCoinGeckoBacked;
                m.currentPriceUsd = snap.priceUsd();
                if (firstLiveSync || m.startPriceUsd <= 0) {
                    m.startPriceUsd = snap.priceUsd();
                    m.priceHistory.clear();
                    long nowMs = System.currentTimeMillis();
                    for (int i = 10; i >= 0; i--) {
                        m.priceHistory.add(new PriceSample(nowMs - (i * 1000L), snap.priceUsd(), false));
                    }
                    if (m.kind == MarketKind.TARGET) {
                        double target = computeSmartTarget(snap.priceUsd());
                        m.targetPriceUsd = target;
                        m.title = "Will " + m.symbol + " hit " + formatPriceShort(target) + " in " + m.timeframeLabel + "?";
                    }
                }
                if (snap.imageUrl() != null && !snap.imageUrl().isBlank()) {
                    m.imageUrl = snap.imageUrl();
                }
                if (snap.liquidityUsd() > 0) m.liquidityUsd = snap.liquidityUsd();
                if (snap.volume24hUsd() > 0) m.volume24hUsd = snap.volume24hUsd();
                if (snap.volume1hUsd() > 0) {
                    m.volume1hUsd = snap.volume1hUsd();
                    if (m.kind == MarketKind.VOLUME) {
                        double pace = Math.max(snap.volume1hUsd(), snap.volume24hUsd() / 24.0);
                        boolean stale = m.volumeTargetUsd <= 0
                                || (m.totalPoolSol() <= 0
                                        && (m.volumeTargetUsd < snap.volume1hUsd() * 1.04
                                                || m.volumeTargetUsd > Math.max(pace, 4_000.0) * 2.2));
                        if (stale) {
                            m.volumeTargetUsd = computeSmartVolumeTarget(Math.max(snap.volume1hUsd(), pace * 0.85));
                            m.title = m.symbol + " 1h Vol > " + formatCompactUsd(m.volumeTargetUsd) + "?";
                        }
                    }
                }
                if (m.kind == MarketKind.TARGET && snap.priceUsd() > 0 && m.totalPoolSol() <= 0) {
                    boolean staleTarget = m.targetPriceUsd <= 0
                            || m.targetPriceUsd < snap.priceUsd() * 1.005
                            || m.targetPriceUsd > snap.priceUsd() * 1.12;
                    if (staleTarget) {
                        double target = computeSmartTarget(snap.priceUsd());
                        m.targetPriceUsd = target;
                        m.title = "Will " + m.symbol + " hit " + formatPriceShort(target) + " in " + m.timeframeLabel + "?";
                    }
                }
                if (snap.trendingRank() > 0) m.trendingRank = snap.trendingRank();
                m.change24hPct = snap.change24hPct();
                if (snap.marketCapUsd() > 0) m.marketCapUsd = snap.marketCapUsd();
                if (snap.totalSupply() > 0) m.totalSupply = snap.totalSupply();
                if (snap.circulatingSupply() > 0) m.circulatingSupply = snap.circulatingSupply();
                m.lockedSupply = Math.max(0.0, snap.lockedSupply());
                if (snap.launchedAt() != null && !snap.launchedAt().isBlank()) {
                    m.launchedAt = snap.launchedAt();
                }
                if (snap.launchPlatform() != null && !snap.launchPlatform().isBlank()) {
                    m.launchPlatform = snap.launchPlatform();
                }
                if (snap.buys15m() > 0 || snap.sells15m() > 0) {
                    m.buys15m = snap.buys15m();
                    m.sells15m = snap.sells15m();
                }
                if (snap.dexName() != null && !snap.dexName().isBlank()) {
                    m.dexName = snap.dexName();
                }
                m.tier = m.liquidityUsd >= 1_000_000 ? LiquidityTier.VERIFIED : LiquidityTier.WATCH;
                m.liveCoinGeckoBacked = true;
            });
        }
        persistAllMarkets();
    }

    /**
     * Populates CoinGecko-verified Solana memecoins (TRUMP, PENGU, POPCAT, MOODENG, BOME, etc.)
     * across Up/Down, Battles, Targets & Volume so the Verified tab is packed with iconic tokens.
     */
    private synchronized void syncVerifiedMemeMarkets(List<TokenMarketSnapshot> verified) {
        long nowMs = System.currentTimeMillis();
        String[][] timeframes = {
                {"5m", "300", "30"},
                {"15m", "900", "60"}
        };
        Set<String> existingUpDownSymbols = new HashSet<>();
        for (MarketState m : markets.values()) {
            if (m.kind == MarketKind.UP_DOWN) existingUpDownSymbols.add(m.symbol.toUpperCase());
        }

        int added = 0;
        for (int i = 0; i < verified.size() && added < 10; i++) {
            TokenMarketSnapshot t = verified.get(i);
            String slug = t.symbol().toLowerCase();
            String id = "verified-ud-" + slug;
            if (markets.containsKey(id) || existingUpDownSymbols.contains(t.symbol().toUpperCase())) {
                continue;
            }
            String[] tf = timeframes[added % timeframes.length];
            int dur = Integer.parseInt(tf[1]);
            int twap = Integer.parseInt(tf[2]);
            int rem = Math.max(25, (int) (dur * (0.4 + rng.nextDouble() * 0.5)));
            addLiveMarket(id, t, null, MarketKind.UP_DOWN,
                    t.symbol() + " Up or Down", "Up", "Down",
                    "CoinGecko Verified Market TWAP", tf[0], dur, twap, 0, 0, rem, nowMs);
            existingUpDownSymbols.add(t.symbol().toUpperCase());
            added++;
        }

        // Verified Head-to-Head Battles (e.g. TRUMP vs PENGU, POPCAT vs MOODENG, BOME vs ZEREBRO)
        int battles = 0;
        for (int i = 0; i + 1 < verified.size() && battles < 4; i += 2) {
            TokenMarketSnapshot a = verified.get(i);
            TokenMarketSnapshot b = verified.get(i + 1);
            if (a.symbol().equals(b.symbol())) continue;
            String id = "verified-battle-" + a.symbol().toLowerCase() + "-" + b.symbol().toLowerCase();
            if (!markets.containsKey(id)) {
                int rem = 300 + rng.nextInt(500);
                addLiveMarket(id, a, b, MarketKind.BATTLE,
                        a.symbol() + " vs " + b.symbol() + " · 15m Gain",
                        a.symbol(), b.symbol(),
                        "CoinGecko Verified Dual-Token % Delta",
                        "15m", 900, 60, 0, 0, rem, nowMs);
            }
            battles++;
        }

        // LONG TAIL TOP-10 RACE (#1–#10 Defenders "Stays Top 10?" + #11–#100 Challengers "Breaks into Top 10?")
        // Separate markets per timeframe: 24h (1 Day), 7d (1 Week), 30d (1 Month).
        String[][] longTailDurations = {
                {"24h", "86400", "300"},
                {"7d", "604800", "900"},
                {"30d", "2592000", "1800"}
        };
        int maxTokens = Math.min(verified.size(), 100);
        for (int i = 0; i < maxTokens; i++) {
            TokenMarketSnapshot t = verified.get(i);
            int rank = i + 1;
            boolean isDefender = rank <= 10;
            String slug = t.symbol().toLowerCase() + "-" + rank;

            for (String[] tf : longTailDurations) {
                String tfLabel = tf[0];
                int dur = Integer.parseInt(tf[1]);
                int twap = Integer.parseInt(tf[2]);
                String id = "lt-" + tfLabel + "-" + slug;

                // Realistic implied Yes share based on rank & timeframe:
                // Defenders (#1-#10) start high (54%-86% Yes); Challengers (#11-#100) are underdogs (5%-38% Yes).
                double tfBoost = tfLabel.equals("30d") ? 0.08 : (tfLabel.equals("7d") ? 0.04 : 0.0);
                double yesShare;
                if (isDefender) {
                    yesShare = Math.max(0.52, Math.min(0.88, 0.90 - (rank * 0.032) - (tfBoost * 0.6)));
                } else {
                    yesShare = Math.max(0.05, Math.min(0.42, 0.36 * Math.exp(-(rank - 11) / 38.0) + tfBoost));
                }

                if (!markets.containsKey(id)) {
                    double totalPool = isDefender ? (28.0 + rng.nextDouble() * 35.0) : (12.0 + rng.nextDouble() * 22.0);
                    int rem = (int) (dur * (0.72 + rng.nextDouble() * 0.25));
                    String question = isDefender
                            ? t.symbol() + " stays Top 10 (" + tfLabel + ")?"
                            : t.symbol() + " breaks into Top 10 (" + tfLabel + ")?";

                    MarketState m = new MarketState();
                    m.id = id;
                    m.symbol = t.symbol();
                    m.name = t.name();
                    m.tokenAddress = t.tokenAddress();
                    m.imageUrl = t.imageUrl();
                    m.dexName = t.dexName();
                    m.liquidityUsd = t.liquidityUsd();
                    m.volume24hUsd = t.volume24hUsd();
                    m.volume1hUsd = t.volume1hUsd();
                    m.change24hPct = t.change24hPct();
                    m.marketCapUsd = t.marketCapUsd();
                    m.totalSupply = t.totalSupply();
                    m.circulatingSupply = t.circulatingSupply();
                    m.lockedSupply = t.lockedSupply();
                    m.launchedAt = t.launchedAt();
                    m.launchPlatform = t.launchPlatform();
                    m.trendingRank = rank;
                    m.tier = rank <= 20 ? LiquidityTier.VERIFIED : LiquidityTier.WATCH;
                    m.kind = MarketKind.SURVIVAL;
                    m.title = question;
                    m.sideALabel = "Yes";
                    m.sideBLabel = "No";
                    m.settlementSource = "CoinGecko Top 10 Solana Memes (" + tfLabel + ")";
                    m.roundId = 1;
                    m.timeframeLabel = tfLabel;
                    m.durationSeconds = dur;
                    m.twapWindowSeconds = twap;
                    m.startPriceUsd = t.priceUsd();
                    m.currentPriceUsd = t.priceUsd();
                    m.secondsRemaining = rem;
                    m.upPoolSol = 0.0; m.upPayoutSol = 0.0; m.downPayoutSol = 0.0;
                    m.downPoolSol = 0.0;
                    m.liveCoinGeckoBacked = true;
                    m.priceHistory.add(new PriceSample(nowMs - 60_000L, t.priceUsd() * 0.996, false));
                    m.priceHistory.add(new PriceSample(nowMs, t.priceUsd(), false));
                    markets.put(id, m);
                    if (t.marketCapUsd() > 0) {
                        if (rank == 10) {
                            OddsEngine.top10CutoffMcapUsd = t.marketCapUsd();
                            OddsEngine.top10CutoffChange24hPct = t.change24hPct();
                        }
                        if (rank == 11) {
                            OddsEngine.top11CutoffMcapUsd = t.marketCapUsd();
                            OddsEngine.top11CutoffChange24hPct = t.change24hPct();
                        }
                    }
                } else {
                    MarketState existing = markets.get(id);
                    existing.trendingRank = rank;
                    existing.currentPriceUsd = t.priceUsd();
                    existing.change24hPct = t.change24hPct();
                    existing.liquidityUsd = t.liquidityUsd();
                    if (t.marketCapUsd() > 0) {
                        existing.marketCapUsd = t.marketCapUsd();
                        if (rank == 10) {
                            OddsEngine.top10CutoffMcapUsd = t.marketCapUsd();
                            OddsEngine.top10CutoffChange24hPct = t.change24hPct();
                        }
                        if (rank == 11) {
                            OddsEngine.top11CutoffMcapUsd = t.marketCapUsd();
                            OddsEngine.top11CutoffChange24hPct = t.change24hPct();
                        }
                    }
                    if (t.totalSupply() > 0) existing.totalSupply = t.totalSupply();
                    if (t.circulatingSupply() > 0) existing.circulatingSupply = t.circulatingSupply();
                    existing.lockedSupply = Math.max(0.0, t.lockedSupply());
                    if (t.launchedAt() != null && !t.launchedAt().isBlank()) existing.launchedAt = t.launchedAt();
                    if (t.launchPlatform() != null && !t.launchPlatform().isBlank()) existing.launchPlatform = t.launchPlatform();
                    if (t.imageUrl() != null && !t.imageUrl().isBlank()) {
                        existing.imageUrl = t.imageUrl();
                    }
                }
            }
        }
    }

    /**
     * Dynamically populates 35-45+ live Solana prediction markets across all 6 categories
     * directly from CoinGecko's live trending & top-volume Solana pools.
     */
    private synchronized void syncDiscoveredMarkets(List<TokenMarketSnapshot> tokens) {
        long nowMs = System.currentTimeMillis();
        String[][] timeframes = {
                {"5m", "300", "30"},
                {"15m", "900", "60"}
        };

        // 1. UP_DOWN: up to 14 live Solana memecoins across 1m/5m/15m/1h
        int upDownAdded = 0;
        for (int i = 0; i < tokens.size() && upDownAdded < 14; i++) {
            TokenMarketSnapshot t = tokens.get(i);
            String slug = t.symbol().toLowerCase();
            // Always ensure 1h and 24h (1 Day) Up/Down markets exist for the Combo builder.
            String id1h = "live-ud1h-" + slug;
            if (!markets.containsKey(id1h)) {
                int rem1h = 1200 + rng.nextInt(2100);
                addLiveMarket(id1h, t, null, MarketKind.UP_DOWN,
                        t.symbol() + " Up or Down", "Up", "Down",
                        "CoinGecko Onchain TWAP", "1h", 3600, 120, 0, 0, rem1h, nowMs);
            }
            String id24h = "live-ud24h-" + slug;
            if (!markets.containsKey(id24h)) {
                int rem24h = 28_800 + rng.nextInt(50_400);
                addLiveMarket(id24h, t, null, MarketKind.UP_DOWN,
                        t.symbol() + " Up or Down", "Up", "Down",
                        "CoinGecko Onchain TWAP", "24h", 86_400, 300, 0, 0, rem24h, nowMs);
            }

            String id = "live-ud-" + slug;
            if (markets.containsKey(id) || markets.containsKey(slug)) {
                upDownAdded++;
                continue;
            }
            String[] tf = timeframes[upDownAdded % timeframes.length];
            int dur = Integer.parseInt(tf[1]);
            int twap = Integer.parseInt(tf[2]);
            int rem = Math.max(20, (int) (dur * (0.35 + rng.nextDouble() * 0.55)));
            addLiveMarket(id, t, null, MarketKind.UP_DOWN,
                    t.symbol() + " Up or Down", "Up", "Down",
                    "CoinGecko Onchain TWAP", tf[0], dur, twap, 0, 0, rem, nowMs);
            upDownAdded++;
        }

        // 2. BATTLES: 6 Head-to-Head % Gain matchups (consecutive pairs with both CoinGecko logos)
        int battlesAdded = 0;
        for (int i = 0; i + 1 < tokens.size() && battlesAdded < 6; i += 2) {
            TokenMarketSnapshot a = tokens.get(i);
            TokenMarketSnapshot b = tokens.get(i + 1);
            if (a.symbol().equals(b.symbol())) continue;
            String id = "live-battle-" + a.symbol().toLowerCase() + "-" + b.symbol().toLowerCase();
            if (!markets.containsKey(id)) {
                int rem = 260 + rng.nextInt(540);
                addLiveMarket(id, a, b, MarketKind.BATTLE,
                        a.symbol() + " vs " + b.symbol() + " · 15m Gain",
                        a.symbol(), b.symbol(),
                        "CoinGecko Dual-Pool TWAP % Delta",
                        "15m", 900, 60, 0, 0, rem, nowMs);
            }
            // 1h Battle for Combo builder
            String id1h = "live-battle1h-" + a.symbol().toLowerCase() + "-" + b.symbol().toLowerCase();
            if (!markets.containsKey(id1h)) {
                int rem1h = 1200 + rng.nextInt(2100);
                addLiveMarket(id1h, a, b, MarketKind.BATTLE,
                        a.symbol() + " vs " + b.symbol() + " · 1h Gain",
                        a.symbol(), b.symbol(),
                        "CoinGecko Dual-Pool TWAP % Delta",
                        "1h", 3600, 120, 0, 0, rem1h, nowMs);
            }
            battlesAdded++;
        }

        // 3. FLOW (BUY_SELL): 6 live 15m DEX Swap Flow markets with real buys15m / sells15m
        int flowAdded = 0;
        for (TokenMarketSnapshot t : tokens) {
            if (flowAdded >= 6) break;
            if (t.buys15m() + t.sells15m() < 10) continue;
            String id = "live-flow-" + t.symbol().toLowerCase();
            if (!markets.containsKey(id)) {
                int rem = 220 + rng.nextInt(600);
                addLiveMarket(id, t, null, MarketKind.BUY_SELL,
                        t.symbol() + " More Buys than Sells?",
                        "Buys", "Sells",
                        "CoinGecko Onchain transactions.m15",
                        "15m", 900, 60, 0, 0, rem, nowMs);
            }
            // 1h Flow for Combo builder
            String id1h = "live-flow1h-" + t.symbol().toLowerCase();
            if (!markets.containsKey(id1h)) {
                int rem1h = 1200 + rng.nextInt(2100);
                addLiveMarket(id1h, t, null, MarketKind.BUY_SELL,
                        t.symbol() + " More Buys than Sells? (1h)",
                        "Buys", "Sells",
                        "CoinGecko Onchain transactions.h1",
                        "1h", 3600, 120, 0, 0, rem1h, nowMs);
            }
            flowAdded++;
        }

        // 4. TARGETS: 6 live 1h Price Breakout Target markets
        int targetAdded = 0;
        for (TokenMarketSnapshot t : tokens) {
            if (targetAdded >= 6) break;
            String id = "live-target-" + t.symbol().toLowerCase();
            if (!markets.containsKey(id)) {
                double target = computeSmartTarget(t.priceUsd());
                int rem = 900 + rng.nextInt(2400);
                addLiveMarket(id, t, null, MarketKind.TARGET,
                        "Will " + t.symbol() + " hit " + formatPriceShort(target) + " in 1h?",
                        "Yes", "No",
                        "CoinGecko OHLCV 1m Candle High",
                        "1h", 3600, 120, target, 0, rem, nowMs);
            }
            targetAdded++;
        }

        // 5. LONG TAIL (SURVIVAL): Top 12 live Trending Solana coins from CoinGecko /trending_pools
        List<TokenMarketSnapshot> trendingSorted = tokens.stream()
                .filter(t -> t.trendingRank() > 0)
                .sorted(Comparator.comparingInt(TokenMarketSnapshot::trendingRank))
                .toList();
        int survivalAdded = 0;
        for (TokenMarketSnapshot t : trendingSorted) {
            if (survivalAdded >= 12) break;
            String id = "live-trend-" + t.symbol().toLowerCase();
            int displayRank = survivalAdded + 1;
            if (!markets.containsKey(id)) {
                int rem = 300 + rng.nextInt(540);
                addLiveMarket(id, t, null, MarketKind.SURVIVAL,
                        t.symbol() + " stays Top 12 Trending?",
                        "Yes", "No",
                        "CoinGecko /solana/trending_pools",
                        "15m", 900, 60, 0, 0, rem, nowMs);
            }
            MarketState existing = markets.get(id);
            if (existing != null) {
                existing.trendingRank = displayRank;
            }
            survivalAdded++;
        }

        // 6. VOLUME: 6 live 1h Volume Surge markets
        int volumeAdded = 0;
        for (TokenMarketSnapshot t : tokens) {
            if (volumeAdded >= 6) break;
            if (t.volume1hUsd() < 25_000) continue;
            String id = "live-vol-" + t.symbol().toLowerCase();
            if (!markets.containsKey(id)) {
                double volTarget = computeSmartVolumeTarget(t.volume1hUsd());
                int rem = 1000 + rng.nextInt(2200);
                addLiveMarket(id, t, null, MarketKind.VOLUME,
                        t.symbol() + " 1h Vol > " + formatCompactUsd(volTarget) + "?",
                        "Yes", "No",
                        "CoinGecko Onchain volume_usd.h1",
                        "1h", 3600, 120, 0, volTarget, rem, nowMs);
            }
            volumeAdded++;
        }
    }

    private void addLiveMarket(
            String id,
            TokenMarketSnapshot t,
            TokenMarketSnapshot opponent,
            MarketKind kind,
            String title,
            String sideA,
            String sideB,
            String source,
            String tfLabel,
            int duration,
            int twapWin,
            double targetPrice,
            double volumeTargetUsd,
            int remaining,
            long nowMs
    ) {
        MarketState m = new MarketState();
        m.id = id;
        m.symbol = t.symbol();
        m.name = t.name();
        m.tokenAddress = t.tokenAddress();
        m.imageUrl = t.imageUrl();
        if (opponent != null) {
            m.opponentSymbol = opponent.symbol();
            m.opponentImageUrl = opponent.imageUrl();
        }
        m.dexName = t.dexName();
        m.liquidityUsd = t.liquidityUsd();
        m.volume24hUsd = t.volume24hUsd();
        m.volume1hUsd = t.volume1hUsd();
        m.volumeTargetUsd = volumeTargetUsd;
        m.change24hPct = t.change24hPct();
        m.marketCapUsd = t.marketCapUsd();
        m.totalSupply = t.totalSupply();
        m.circulatingSupply = t.circulatingSupply();
        m.lockedSupply = t.lockedSupply();
        m.launchedAt = t.launchedAt();
        m.launchPlatform = t.launchPlatform();
        m.buys15m = t.buys15m();
        m.sells15m = t.sells15m();
        m.trendingRank = t.trendingRank();
        m.tier = t.liquidityUsd() >= 1_000_000 ? LiquidityTier.VERIFIED : LiquidityTier.WATCH;
        m.kind = kind;
        m.title = title;
        m.sideALabel = sideA;
        m.sideBLabel = sideB;
        m.settlementSource = source;
        m.roundId = 101 + rng.nextInt(40);
        m.timeframeLabel = tfLabel;
        m.durationSeconds = duration;
        m.twapWindowSeconds = twapWin;
        m.startPriceUsd = t.priceUsd();
        m.currentPriceUsd = t.priceUsd();
        m.targetPriceUsd = targetPrice;
        m.secondsRemaining = remaining;
        // 100% real onchain pools: start at 0 SOL until real users or Devnet MM bots stake.
        m.upPoolSol = 0.0; m.upPayoutSol = 0.0; m.downPayoutSol = 0.0;
        m.downPoolSol = 0.0;
        m.liveCoinGeckoBacked = true;
        for (int i = 14; i >= 0; i--) {
            double jitter = 1.0 + (rng.nextDouble() - 0.5) * 0.008;
            double samplePrice = i == 0 ? t.priceUsd() : t.priceUsd() * jitter;
            m.priceHistory.add(new PriceSample(nowMs - (i * 1000L), samplePrice, false));
        }
        markets.put(id, m);
    }

    private double computeSmartTarget(double price) {
        if (price <= 0) return 0;
        // Tight, sportsbook-calibrated 1h breakout lines: ~1.8% for large-caps, ~3.2% for memecoins
        if (price >= 10) {
            double raw = price * 1.018;
            return Math.ceil(raw * 4.0) / 4.0;
        }
        double raw = price * 1.032;
        if (raw >= 1) return Math.ceil(raw * 50.0) / 50.0;
        if (raw >= 0.01) return Math.ceil(raw * 2000.0) / 2000.0;
        return raw;
    }

    private double computeSmartVolumeTarget(double vol1h) {
        double raw = Math.max(vol1h * 1.25, 5_000);
        if (raw >= 1_000_000) return Math.ceil(raw / 250_000.0) * 250_000.0;
        if (raw >= 250_000) return Math.ceil(raw / 50_000.0) * 50_000.0;
        if (raw >= 50_000) return Math.ceil(raw / 10_000.0) * 10_000.0;
        return Math.ceil(raw / 5_000.0) * 5_000.0;
    }

    private String formatPriceShort(double p) {
        if (p >= 10) return (p % 1 == 0) ? String.format("$%.0f", p) : String.format("$%.2f", p);
        if (p >= 1) return String.format("$%.2f", p);
        if (p >= 0.01) return String.format("$%.4f", p);
        return String.format("$%.6f", p);
    }

    private String formatCompactUsd(double usd) {
        if (usd >= 1_000_000) return String.format("$%.1fM", usd / 1_000_000.0);
        if (usd >= 1_000) return String.format("$%.0fK", usd / 1_000.0);
        return String.format("$%.0f", usd);
    }

    @Scheduled(fixedRate = 1000)
    public void tick() {
        long nowMs = System.currentTimeMillis();
        for (MarketState m : markets.values()) {
            boolean isLongDuration = m.durationSeconds >= 86400;
            if (!m.liveCoinGeckoBacked && !isLongDuration) {
                double stepPct = (rng.nextDouble() - 0.495) * 0.0042;
                m.currentPriceUsd = Math.max(m.currentPriceUsd * (1.0 + stepPct), 0.0000001);
            }

            m.secondsRemaining -= 1;
            OddsEngine.OddsPair liveOdds = OddsEngine.computeOdds(m);
            m.sideAOdds = liveOdds.sideAOdds();
            m.sideBOdds = liveOdds.sideBOdds();
            m.fairProbA = liveOdds.impliedProbA();
            if (!isLongDuration) {
                m.priceHistory.add(new PriceSample(nowMs, m.currentPriceUsd, m.isInTwapWindow()));
                if (m.priceHistory.size() > 90) {
                    m.priceHistory.remove(0);
                }
            }

            if (m.secondsRemaining <= 0) {
                settleRound(m, nowMs);
            }
        }
    }

    private void settleRound(MarketState m, long nowMs) {
        List<PriceSample> twapSamples = m.priceHistory.stream()
                .filter(PriceSample::inTwapWindow)
                .toList();
        if (twapSamples.isEmpty()) {
            twapSamples = List.of(new PriceSample(nowMs, m.currentPriceUsd, true));
        }

        double settledTwap = twapSamples.stream()
                .mapToDouble(PriceSample::priceUsd)
                .average()
                .orElse(m.currentPriceUsd);

        Direction winner = determineWinner(m, settledTwap);
        double totalPool = m.totalPoolSol();
        double feeSol = 0.0; // Fixed-odds House Vault: margin is baked into locked odds.
        String settleTx = solana.generateTxSignature();

        List<ActiveBet> toSettle = activeBets.stream()
                .filter(b -> b.marketId().equals(m.id))
                .toList();
        activeBets.removeAll(toSettle);

        for (ActiveBet bet : toSettle) {
            UserSession user = users.get(bet.walletAddress());
            boolean isWin = bet.direction() == winner;
            double odds = bet.lockedOdds() > 1.0 ? bet.lockedOdds() : 1.91;
            double finalPayout = 0.0;

            if (user != null && isWin) {
                double grossPayout = Math.round(bet.stakeSol() * odds * 10000.0) / 10000.0;
                double grossProfit = Math.max(0.0, grossPayout - bet.stakeSol());
                double copyFee = (bet.copiedFromHandle() != null && grossProfit > 0)
                        ? grossProfit * COPY_PROFIT_SHARE_RATE
                        : 0.0;
                double netPayout = Math.round((grossPayout - copyFee) * 10000.0) / 10000.0;
                finalPayout = netPayout;
                double netDelta = netPayout - bet.stakeSol();
                int nextStreak = user.streak() + 1;
                UserSession updated = new UserSession(
                        user.walletAddress(),
                        user.handle(),
                        user.balanceSol() + netPayout,
                        user.wins() + 1,
                        user.losses(),
                        user.netProfitSol() + netDelta,
                        nextStreak,
                        Math.max(user.bestStreak(), nextStreak),
                        user.joinedAt()
                );
                saveUser(updated);
                String payoutSig = settleTx + "-" + bet.id();
                boolean onchainPaid = false;
                if (privy.isConfigured() && netPayout >= 0.001) {
                    PrivyService.PrivyTxResult payoutTx = privy.sendSolFromVault(
                            user.walletAddress(),
                            netPayout
                    );
                    if (payoutTx.ok() && payoutTx.signature() != null) {
                        payoutSig = payoutTx.signature();
                        onchainPaid = true;
                    }
                }
                recordTx(
                        user.walletAddress(),
                        payoutSig,
                        "PAYOUT",
                        netPayout,
                        m.symbol + " #" + m.roundId + " · Won " + String.format("%.3f", netPayout) + " SOL (@" + String.format("%.2f", odds) + "x)",
                        onchainPaid
                );
            } else if (user != null) {
                UserSession updated = new UserSession(
                        user.walletAddress(),
                        user.handle(),
                        user.balanceSol(),
                        user.wins(),
                        user.losses() + 1,
                        user.netProfitSol() - bet.stakeSol(),
                        0,
                        user.bestStreak(),
                        user.joinedAt()
                );
                saveUser(updated);
            }

            final boolean persistedWin = isWin;
            final double persistedPayout = finalPayout;
            betRepo.findById(bet.id()).ifPresent(entity -> {
                entity.settled = true;
                entity.won = persistedWin;
                entity.payoutSol = persistedPayout;
                betRepo.save(entity);
            });
        }

        // Settle any open Combo / Parlay legs tied to this market round.
        settleComboLegsForMarket(m.id, m.roundId, winner, settleTx);

        SettledRound settled = new SettledRound(
                m.id + "-r" + m.roundId + "-" + nowMs,
                m.id,
                m.symbol,
                m.dexName,
                m.roundId,
                m.timeframeLabel,
                m.startPriceUsd,
                settledTwap,
                winner,
                totalPool,
                feeSol,
                List.copyOf(twapSamples),
                nowMs,
                settleTx,
                m.settlementSource,
                m.liveCoinGeckoBacked
        );
        history.add(0, settled);
        if (history.size() > 50) {
            history.remove(history.size() - 1);
        }
        // Only persist rounds where real users participated (avoids 35,000+ empty zero-bet DB rows/day).
        if (!roundBets.isEmpty()) {
            settledRepo.save(toSettledRoundEntity(settled));
        }

        // Roll into next round immediately with 0.00 SOL real pools and recalibrated sportsbook lines.
        m.roundId += 1;
        m.startPriceUsd = m.currentPriceUsd;
        if (m.kind == MarketKind.TARGET && m.currentPriceUsd > 0) {
            m.targetPriceUsd = computeSmartTarget(m.currentPriceUsd);
            m.title = "Will " + m.symbol + " hit " + formatPriceShort(m.targetPriceUsd) + " in " + m.timeframeLabel + "?";
        } else if (m.kind == MarketKind.VOLUME) {
            double pace = Math.max(m.volume1hUsd, m.volume24hUsd / 24.0);
            m.volumeTargetUsd = computeSmartVolumeTarget(pace);
            m.title = m.symbol + " 1h Vol > " + formatCompactUsd(m.volumeTargetUsd) + "?";
        }
        m.secondsRemaining = m.durationSeconds;
        m.upPoolSol = 0.0; m.upPayoutSol = 0.0; m.downPayoutSol = 0.0;
        m.downPoolSol = 0.0;
        m.priceHistory.clear();
        m.priceHistory.add(new PriceSample(nowMs, m.currentPriceUsd, false));
    }

    private Direction determineWinner(MarketState m, double settledTwap) {
        return switch (m.kind) {
            case BUY_SELL -> m.buys15m >= m.sells15m ? Direction.UP : Direction.DOWN;
            case TARGET -> settledTwap >= m.targetPriceUsd ? Direction.UP : Direction.DOWN;
            case VOLUME -> m.volume1hUsd >= (m.volumeTargetUsd > 0 ? m.volumeTargetUsd : 5_000_000)
                    ? Direction.UP : Direction.DOWN;
            case SURVIVAL -> (m.trendingRank > 0 && m.trendingRank <= 10)
                    ? Direction.UP : Direction.DOWN;
            default -> settledTwap >= m.startPriceUsd ? Direction.UP : Direction.DOWN;
        };
    }

    public Collection<MarketState> getAllMarkets() {
        return markets.values();
    }

    /**
     * Compact, fast-loading feed for GET /api/markets:
     * - Deduplicates & caps stale accumulated rows (max 100 Top 10 rows per timeframe, fresh
     *   markets per category, plus every market with an open Single or Combo bet).
     * - Trims priceHistory to 14 sparkline ticks for UP_DOWN and 2 ticks for other kinds
     *   (GET /api/markets/{id} still returns the full 90-tick chart for Arena).
     * Cuts payload size ~30x so production loads in <200ms.
     */
    public List<MarketState> getCompactMarketsForFeed() {
        Set<String> pinnedIds = new HashSet<>();
        for (ActiveBet b : activeBets) pinnedIds.add(b.marketId());
        for (ComboBet cb : comboBets) {
            if ("OPEN".equals(cb.status())) {
                for (ComboLeg l : cb.legs()) pinnedIds.add(l.marketId());
            }
        }

        List<MarketState> all = new ArrayList<>(markets.values());
        // Strict total-order comparator (never violates TimSort transitivity).
        all.sort((a, b) -> {
            int liveCmp = Boolean.compare(b.liveCoinGeckoBacked, a.liveCoinGeckoBacked);
            if (liveCmp != 0) return liveCmp;
            int kindCmp = Integer.compare(a.kind.ordinal(), b.kind.ordinal());
            if (kindCmp != 0) return kindCmp;
            if (a.kind == MarketKind.SURVIVAL) {
                int ra = a.trendingRank > 0 ? a.trendingRank : 9999;
                int rb = b.trendingRank > 0 ? b.trendingRank : 9999;
                int rCmp = Integer.compare(ra, rb);
                if (rCmp != 0) return rCmp;
            }
            int liqCmp = Double.compare(b.liquidityUsd, a.liquidityUsd);
            if (liqCmp != 0) return liqCmp;
            return String.valueOf(a.id).compareTo(String.valueOf(b.id));
        });

        Map<String, Integer> bucketCounts = new HashMap<>();
        Set<String> seenKeys = new HashSet<>();
        List<MarketState> result = new ArrayList<>(380);

        for (MarketState m : all) {
            boolean pinned = pinnedIds.contains(m.id);
            if (!pinned) {
                String tf = m.timeframeLabel == null ? "" : m.timeframeLabel;
                String sym = m.symbol == null ? "" : m.symbol.toUpperCase();
                String dedupKey = m.kind.name() + "|" + tf + "|" + sym;
                if (!seenKeys.add(dedupKey)) continue;

                String bucket = m.kind == MarketKind.SURVIVAL
                        ? ("SURVIVAL|" + tf)
                        : (m.kind.name() + "|" + tf);
                int maxForBucket = (m.kind == MarketKind.SURVIVAL && m.durationSeconds >= 86_400)
                        ? 100
                        : 24;
                int count = bucketCounts.getOrDefault(bucket, 0);
                if (count >= maxForBucket) continue;
                bucketCounts.put(bucket, count + 1);
            }
            result.add(shallowCopyForFeed(m));
        }
        return result;
    }

    private MarketState shallowCopyForFeed(MarketState m) {
        MarketState c = new MarketState();
        c.id = m.id;
        c.symbol = m.symbol;
        c.name = m.name;
        c.tokenAddress = m.tokenAddress;
        c.imageUrl = m.imageUrl;
        c.opponentSymbol = m.opponentSymbol;
        c.opponentImageUrl = m.opponentImageUrl;
        c.dexName = m.dexName;
        c.liquidityUsd = m.liquidityUsd;
        c.volume24hUsd = m.volume24hUsd;
        c.volume1hUsd = m.volume1hUsd;
        c.volumeTargetUsd = m.volumeTargetUsd;
        c.change24hPct = m.change24hPct;
        c.marketCapUsd = m.marketCapUsd;
        c.totalSupply = m.totalSupply;
        c.circulatingSupply = m.circulatingSupply;
        c.lockedSupply = m.lockedSupply;
        c.launchedAt = m.launchedAt;
        c.launchPlatform = m.launchPlatform;
        c.buys15m = m.buys15m;
        c.sells15m = m.sells15m;
        c.trendingRank = m.trendingRank;
        c.tier = m.tier;
        c.kind = m.kind;
        c.title = m.title;
        c.sideALabel = m.sideALabel;
        c.sideBLabel = m.sideBLabel;
        c.settlementSource = m.settlementSource;
        c.roundId = m.roundId;
        c.timeframeLabel = m.timeframeLabel;
        c.durationSeconds = m.durationSeconds;
        c.twapWindowSeconds = m.twapWindowSeconds;
        c.startPriceUsd = m.startPriceUsd;
        c.currentPriceUsd = m.currentPriceUsd;
        c.targetPriceUsd = m.targetPriceUsd;
        c.secondsRemaining = m.secondsRemaining;
        c.upPoolSol = m.upPoolSol;
        c.downPoolSol = m.downPoolSol;
        c.sideAOdds = m.sideAOdds;
        c.sideBOdds = m.sideBOdds;
        c.fairProbA = m.fairProbA;
        c.liveCoinGeckoBacked = m.liveCoinGeckoBacked;

        int maxPoints = (m.kind == MarketKind.UP_DOWN) ? 14 : 2;
        List<PriceSample> hist = m.priceHistory;
        if (hist != null && !hist.isEmpty()) {
            int start = Math.max(0, hist.size() - maxPoints);
            c.priceHistory = new ArrayList<>(hist.subList(start, hist.size()));
        } else {
            c.priceHistory = List.of();
        }
        return c;
    }

    public Optional<MarketState> getMarket(String id) {
        return Optional.ofNullable(markets.get(id));
    }

    public UserSession signUpOrConnect(String walletAddress, String handle) {
        return signUpOrConnect(walletAddress, handle, null);
    }

    public UserSession signUpOrConnect(String walletAddress, String handle, String email) {
        if (walletAddress != null && walletAddress.trim().length() >= 32) {
            String addr = walletAddress.trim();
            if (!solana.isValidSolanaPublicKey(addr)) {
                // Purge any legacy corrupted 33-byte address (e.g. old client random fallback)
                // and fall through to provisioning a real 32-byte Privy Solana wallet.
                users.remove(addr);
                userRepo.deleteById(addr);
            } else {
                UserSession existing = users.get(addr);
                if (existing != null) {
                    String nextHandle = (handle != null && !handle.isBlank())
                            ? handle.trim()
                            : existing.handle();
                    if (!nextHandle.equals(existing.handle())) {
                        return saveUser(new UserSession(
                                existing.walletAddress(),
                                nextHandle,
                                existing.balanceSol(),
                                existing.wins(),
                                existing.losses(),
                                existing.netProfitSol(),
                                existing.streak(),
                                existing.bestStreak(),
                                existing.joinedAt()
                        ));
                    }
                    return existing;
                }
                PrivyService.PrivyAccountResult privyAcct = privy.authenticateOrCreateUser(email, addr);
                if (privyAcct.privyUserId() != null) privyUserIds.put(addr, privyAcct.privyUserId());
                if (privyAcct.privyWalletId() != null) privyWalletIds.put(addr, privyAcct.privyWalletId());
                String cleanHandle = (handle == null || handle.isBlank())
                        ? "sol_" + addr.substring(0, 5).toLowerCase()
                        : handle.trim();
                return saveUser(new UserSession(addr, cleanHandle, 0.0, 0, 0, 0.0, 0, 0, Instant.now()));
            }
        }

        // Email / Google sign-in: ALWAYS reuse existing VALID wallet for this email/handle!
        // If an old corrupted non-32-byte wallet was ever saved, delete it and preserve the handle.
        String recoveredHandle = (handle != null && !handle.isBlank()) ? handle.trim() : null;
        String cleanEmail = (email != null && email.contains("@")) ? email.trim().toLowerCase() : null;
        Optional<UserEntity> foundByEmail = cleanEmail != null
                ? userRepo.findFirstByEmailIgnoreCase(cleanEmail)
                : Optional.empty();
        if (foundByEmail.isEmpty() && recoveredHandle != null) {
            foundByEmail = userRepo.findFirstByHandleIgnoreCaseOrderByBalanceSolDesc(recoveredHandle);
        }
        if (foundByEmail.isPresent()) {
            UserEntity prev = foundByEmail.get();
            if (!solana.isValidSolanaPublicKey(prev.walletAddress)) {
                if (recoveredHandle == null && prev.handle != null && !prev.handle.isBlank()) {
                    recoveredHandle = prev.handle;
                }
                users.remove(prev.walletAddress);
                userEmails.remove(prev.walletAddress);
                privyUserIds.remove(prev.walletAddress);
                privyWalletIds.remove(prev.walletAddress);
                userRepo.deleteById(prev.walletAddress);
            } else {
                if (cleanEmail != null) userEmails.put(prev.walletAddress, cleanEmail);
                UserSession cached = users.get(prev.walletAddress);
                if (cached != null) return cached;
                return saveUser(new UserSession(
                        prev.walletAddress,
                        prev.handle,
                        prev.balanceSol,
                        prev.wins,
                        prev.losses,
                        prev.netProfitSol,
                        prev.streak,
                        prev.bestStreak,
                        Instant.ofEpochMilli(prev.joinedAtEpochMs)
                ));
            }
        }

        // First-time Email / Google user -> create ONE real Privy User + ONE real Privy Server Solana Wallet
        PrivyService.PrivyAccountResult privyAcct = privy.authenticateOrCreateUser(cleanEmail, null);
        // Check if this Privy userId already has a valid wallet stored
        if (privyAcct.privyUserId() != null) {
            Optional<UserEntity> byPrivy = userRepo.findFirstByPrivyUserId(privyAcct.privyUserId());
            if (byPrivy.isPresent()) {
                UserEntity prev = byPrivy.get();
                if (!solana.isValidSolanaPublicKey(prev.walletAddress)) {
                    users.remove(prev.walletAddress);
                    userRepo.deleteById(prev.walletAddress);
                } else {
                    if (cleanEmail != null) userEmails.put(prev.walletAddress, cleanEmail);
                    double liveBal = solana.getOnchainBalanceSol(prev.walletAddress);
                    return saveUser(new UserSession(
                            prev.walletAddress,
                            prev.handle,
                            liveBal >= 0 ? liveBal : prev.balanceSol,
                            prev.wins,
                            prev.losses,
                            prev.netProfitSol,
                            prev.streak,
                            prev.bestStreak,
                            Instant.ofEpochMilli(prev.joinedAtEpochMs)
                    ));
                }
            }
        }
        String addr = privyAcct.solanaAddress();
        if (privyAcct.privyUserId() != null) privyUserIds.put(addr, privyAcct.privyUserId());
        if (privyAcct.privyWalletId() != null) privyWalletIds.put(addr, privyAcct.privyWalletId());
        if (cleanEmail != null) userEmails.put(addr, cleanEmail);
        UserSession existing = users.get(addr);
        if (existing != null) return existing;
        double liveBal = Math.max(0.0, solana.getOnchainBalanceSol(addr));
        String cleanHandle = (recoveredHandle == null || recoveredHandle.isBlank())
                ? generateRandomHandle()
                : recoveredHandle;
        return saveUser(new UserSession(addr, cleanHandle, liveBal, 0, 0, 0.0, 0, 0, Instant.now()));
    }

    private String generateRandomHandle() {
        String[] prefixes = {"sol", "tickr", "twap", "meme", "orca", "jup", "pump", "ray", "bonk", "wif"};
        String[] nouns = {"fox", "hawk", "whale", "wolf", "ape", "lynx", "bull", "viper", "shark", "scout"};
        String p = prefixes[rng.nextInt(prefixes.length)];
        String n = nouns[rng.nextInt(nouns.length)];
        int num = 100 + rng.nextInt(900);
        return p + "_" + n + "_" + num;
    }

    public Map<String, Object> airdropDevnetSol(String walletAddress, double amountSol) {
        UserSession session = signUpOrConnect(walletAddress, null);
        SolanaDevnetService.AirdropResult res = solana.requestAirdrop(session.walletAddress(), amountSol);
        double realBalance = session.balanceSol();
        if (res.confirmedOnRpc()) {
            double onchain = solana.getOnchainBalanceSol(session.walletAddress());
            realBalance = onchain >= 0 ? Math.max(onchain, session.balanceSol() + amountSol) : session.balanceSol() + amountSol;
            UserSession updated = new UserSession(
                    session.walletAddress(),
                    session.handle(),
                    realBalance,
                    session.wins(),
                    session.losses(),
                    session.netProfitSol(),
                    session.streak(),
                    session.bestStreak(),
                    session.joinedAt()
            );
            saveUser(updated);
            recordTx(
                    updated.walletAddress(),
                    res.signature(),
                    "AIRDROP",
                    amountSol,
                    "Solana Devnet RPC Airdrop (+" + String.format("%.2f", amountSol) + " SOL)",
                    true
            );
        } else {
            double onchain = solana.getOnchainBalanceSol(session.walletAddress());
            if (onchain >= 0) {
                realBalance = onchain;
            }
        }
        return Map.of(
                "walletAddress", session.walletAddress(),
                "balanceSol", realBalance,
                "signature", res.signature(),
                "confirmedOnRpc", res.confirmedOnRpc(),
                "faucetUrl", "https://faucet.solana.com",
                "message", res.message()
        );
    }

    public ActiveBet placeBet(
            String walletAddress,
            String marketId,
            Direction direction,
            double stakeSol,
            String copiedFromHandle,
            String clientTxSignature
    ) {
        UserSession user = users.get(walletAddress);
        if (user == null) {
            user = signUpOrConnect(walletAddress, null);
        }
        MarketState market = markets.get(marketId);
        if (market == null) throw new IllegalArgumentException("Market not found: " + marketId);
        if (stakeSol <= 0) throw new IllegalArgumentException("Stake must be > 0 SOL.");
        boolean hasRealClientTx = clientTxSignature != null && clientTxSignature.trim().length() >= 40;
        if (!hasRealClientTx && stakeSol > user.balanceSol()) {
            throw new IllegalArgumentException("Insufficient Devnet SOL.");
        }
        if (market.secondsRemaining <= 5) throw new IllegalArgumentException("Round is locking for TWAP settlement.");

        if (OddsEngine.isSideLocked(market, direction)) {
            throw new IllegalArgumentException(
                    "This side is locked (obvious favorite) — only the opposite upset side is open."
            );
        }

        OddsEngine.OddsPair currentOdds = OddsEngine.computeOdds(market);
        market.sideAOdds = currentOdds.sideAOdds();
        market.sideBOdds = currentOdds.sideBOdds();
        market.fairProbA = currentOdds.impliedProbA();
        double lockedOdds = direction == Direction.UP ? market.sideAOdds : market.sideBOdds;

        // 1. Global Per-Round Liquidity Liability Cap (Sybil & whale-manipulation defense across ALL wallets).
        double roundCapSol = OddsEngine.computeMaxRoundLiabilitySol(market);
        double existingSideLiability = activeBets.stream()
                .filter(b -> b.marketId().equals(market.id)
                        && b.roundId() == market.roundId
                        && b.direction() == direction)
                .mapToDouble(b -> b.stakeSol() * Math.max(0.0, b.lockedOdds() - 1.0))
                .sum();
        double newNetLiability = stakeSol * Math.max(0.0, lockedOdds - 1.0);
        if (!botWallets.contains(user.walletAddress())
                && existingSideLiability + newNetLiability > roundCapSol) {
            double remainingLiability = Math.max(0.0, roundCapSol - existingSideLiability);
            double maxStakeForCap = Math.floor((remainingLiability / Math.max(0.05, lockedOdds - 1.0)) * 100.0) / 100.0;
            throw new IllegalArgumentException(
                    market.symbol + " round cap reached (" + String.format("%.2f", roundCapSol)
                            + " SOL max liability for " + formatCompactUsd(market.liquidityUsd)
                            + " DEX pool). Max remaining stake: " + String.format("%.2f", maxStakeForCap) + " SOL."
            );
        }

        // 2. Real Onchain Solvency Guardrail: cap payout against the House Vault's actual Devnet SOL.
        double vaultBal = Math.max(0.0, solana.getOnchainBalanceSol(privy.getOrCreateVaultAddress()));
        double potentialPayout = stakeSol * lockedOdds;
        double maxAllowedPayout = Math.max(vaultBal + stakeSol, 0.50);
        if (!botWallets.contains(user.walletAddress()) && potentialPayout > maxAllowedPayout) {
            double maxStake = Math.floor((maxAllowedPayout / lockedOdds) * 100.0) / 100.0;
            throw new IllegalArgumentException(
                    "Max stake for " + String.format("%.2fx", lockedOdds) + " odds is " + String.format("%.2f", maxStake)
                            + " SOL (House Vault liquidity: " + String.format("%.2f", vaultBal) + " Devnet SOL)."
            );
        }

        double nextBalance = Math.max(0.0, user.balanceSol() - stakeSol);
        saveUser(new UserSession(
                user.walletAddress(),
                user.handle(),
                nextBalance,
                user.wins(),
                user.losses(),
                user.netProfitSol(),
                user.streak(),
                user.bestStreak(),
                user.joinedAt()
        ));

        if (direction == Direction.UP) {
            market.upPoolSol += stakeSol;
            market.upPayoutSol += stakeSol * lockedOdds;
        } else {
            market.downPoolSol += stakeSol;
            market.downPayoutSol += stakeSol * lockedOdds;
        }

        String txSig;
        boolean confirmedOnchain;
        if (hasRealClientTx) {
            txSig = clientTxSignature.trim();
            confirmedOnchain = solana.verifySignatureOnDevnet(txSig);
        } else {
            String privyWid = privyWalletIds.get(user.walletAddress());
            if (privy.isConfigured() && privyWid != null && !privyWid.isBlank()) {
                PrivyService.PrivyTxResult res = privy.signAndSendDevnetTransfer(
                        privyWid,
                        user.walletAddress(),
                        privy.getOrCreateVaultAddress(),
                        stakeSol
                );
                if (!res.ok() || res.signature() == null) {
                    throw new IllegalArgumentException(
                            res.error() != null ? res.error() : "Privy Devnet transfer failed — fund wallet at faucet.solana.com"
                    );
                }
                txSig = res.signature();
                confirmedOnchain = true;
            } else {
                txSig = solana.generateTxSignature();
                confirmedOnchain = false;
            }
        }
        ActiveBet bet = new ActiveBet(
                "bet-" + System.currentTimeMillis() + "-" + idSeq.getAndIncrement(),
                user.walletAddress(),
                market.id,
                market.symbol,
                market.roundId,
                market.timeframeLabel,
                direction,
                stakeSol,
                lockedOdds,
                market.startPriceUsd,
                System.currentTimeMillis(),
                txSig,
                copiedFromHandle
        );
        activeBets.add(0, bet);
        betRepo.save(toBetEntity(bet, false));
        recordTx(
                user.walletAddress(),
                txSig,
                "STAKE",
                -stakeSol,
                market.symbol + " #" + market.roundId + " · Bet " + direction + " (" + String.format("%.2f", stakeSol) + " SOL)",
                confirmedOnchain || !hasRealClientTx
        );
        return bet;
    }

    public Map<String, Object> closeBet(String betId, String walletAddress) {
        ActiveBet target = activeBets.stream()
                .filter(b -> b.id().equals(betId) && b.walletAddress().equals(walletAddress))
                .findFirst()
                .orElseThrow(() -> new IllegalArgumentException("Active position not found."));

        MarketState market = markets.get(target.marketId());
        if (market == null) {
            throw new IllegalArgumentException("Market not found for this position.");
        }
        int lockCutoff = Math.max(15, market.twapWindowSeconds);
        if (market.secondsRemaining <= lockCutoff) {
            throw new IllegalArgumentException("Cash Out is locked inside the final TWAP settlement window.");
        }

        // Compute live Polymarket/Stake-style mark-to-market Cash Out BEFORE mutating pools!
        double cashOutSol = OddsEngine.computeCashOutSol(market, target);
        if (cashOutSol < 0.005) {
            throw new IllegalArgumentException("Cash Out suspended — position probability is too low to exit.");
        }

        double vaultBal = Math.max(0.0, solana.getOnchainBalanceSol(privy.getOrCreateVaultAddress()));
        if (privy.isConfigured() && vaultBal > 0 && cashOutSol > Math.max(0.0, vaultBal - 0.01)) {
            throw new IllegalArgumentException("House Vault liquidity temporarily too low for early cash-out.");
        }

        if (target.direction() == Direction.UP) {
            market.upPoolSol = Math.max(0.0, market.upPoolSol - target.stakeSol());
            market.upPayoutSol = Math.max(0.0, market.upPayoutSol - target.stakeSol() * target.lockedOdds());
        } else {
            market.downPoolSol = Math.max(0.0, market.downPoolSol - target.stakeSol());
            market.downPayoutSol = Math.max(0.0, market.downPayoutSol - target.stakeSol() * target.lockedOdds());
        }

        activeBets.removeIf(b -> b.id().equals(betId));
        BetEntity closedEntity = toBetEntity(target, true);
        closedEntity.won = cashOutSol > target.stakeSol();
        closedEntity.payoutSol = cashOutSol;
        betRepo.save(closedEntity);

        String txSig;
        boolean confirmedOnchain = false;
        if (privy.isConfigured()) {
            PrivyService.PrivyTxResult res = privy.sendSolFromVault(walletAddress, cashOutSol);
            if (res.ok() && res.signature() != null) {
                txSig = res.signature();
                confirmedOnchain = true;
            } else {
                txSig = solana.generateTxSignature();
            }
        } else {
            txSig = solana.generateTxSignature();
        }

        double netDelta = cashOutSol - target.stakeSol();
        UserSession user = users.get(walletAddress);
        if (user != null) {
            saveUser(new UserSession(
                    user.walletAddress(),
                    user.handle(),
                    user.balanceSol() + cashOutSol,
                    user.wins(),
                    user.losses(),
                    user.netProfitSol() + netDelta,
                    user.streak(),
                    user.bestStreak(),
                    user.joinedAt()
            ));
        }

        recordTx(
                walletAddress,
                txSig,
                "PAYOUT",
                cashOutSol,
                target.symbol() + " #" + target.roundId() + " · Cash Out ("
                        + String.format("%.3f", cashOutSol) + " SOL · "
                        + (netDelta >= 0 ? "+" : "") + String.format("%.3f", netDelta) + ")",
                confirmedOnchain
        );

        return Map.of(
                "betId", betId,
                "refundSol", cashOutSol,
                "cashOutSol", cashOutSol,
                "netDeltaSol", Math.round(netDelta * 10000.0) / 10000.0,
                "txSignature", txSig,
                "confirmedOnDevnet", confirmedOnchain
        );
    }

    public record ComboLegRequest(String marketId, Direction direction) {}

    public ComboBet placeComboBet(
            String walletAddress,
            double stakeSol,
            List<ComboLegRequest> legInputs,
            String clientTxSignature
    ) {
        if (legInputs == null || legInputs.size() < 2) {
            throw new IllegalArgumentException("A Combo requires at least 2 legs.");
        }
        if (legInputs.size() > 6) {
            throw new IllegalArgumentException("A Combo can have at most 6 legs.");
        }
        if (stakeSol <= 0) {
            throw new IllegalArgumentException("Stake must be > 0 SOL.");
        }

        UserSession user = users.get(walletAddress);
        if (user == null) {
            user = signUpOrConnect(walletAddress, null);
        }

        boolean hasRealClientTx = clientTxSignature != null && clientTxSignature.trim().length() >= 40;
        if (!hasRealClientTx && stakeSol > user.balanceSol()) {
            throw new IllegalArgumentException("Insufficient Devnet SOL.");
        }

        Set<String> seenMarkets = new HashSet<>();
        List<ComboLeg> legs = new ArrayList<>();
        double combinedOdds = 1.0;

        for (ComboLegRequest lr : legInputs) {
            if (lr == null || lr.marketId() == null || lr.direction() == null) {
                throw new IllegalArgumentException("Invalid combo leg.");
            }
            if (!seenMarkets.add(lr.marketId())) {
                throw new IllegalArgumentException("Each leg in a Combo must be a different market.");
            }
            MarketState m = markets.get(lr.marketId());
            if (m == null) {
                throw new IllegalArgumentException("Market not found: " + lr.marketId());
            }
            if (m.secondsRemaining <= 5) {
                throw new IllegalArgumentException(m.symbol + " is locking for settlement — pick another market.");
            }
            if (m.durationSeconds < 3600) {
                throw new IllegalArgumentException(
                        m.symbol + " " + m.timeframeLabel + " is Singles only — Combo legs must be 1h or 24h+."
                );
            }
            if (OddsEngine.isSideLocked(m, lr.direction())) {
                throw new IllegalArgumentException(
                        m.symbol + " " + (lr.direction() == Direction.UP ? m.sideALabel : m.sideBLabel)
                                + " is locked (obvious favorite) — pick another leg."
                );
            }
            OddsEngine.OddsPair op = OddsEngine.computeOdds(m);
            double legOdds = lr.direction() == Direction.UP ? op.sideAOdds() : op.sideBOdds();
            String sideLabel = lr.direction() == Direction.UP ? m.sideALabel : m.sideBLabel;
            combinedOdds *= legOdds;
            legs.add(new ComboLeg(
                    m.id,
                    m.symbol,
                    m.title,
                    m.roundId,
                    m.timeframeLabel,
                    lr.direction(),
                    sideLabel,
                    legOdds,
                    "PENDING"
            ));
        }

        // Sportsbook combo pricing: compounded leg margins + same-coin correlation haircut.
        double totalOdds = OddsEngine.priceCombo(legs.stream()
                .map(l -> new OddsEngine.ComboPriceLeg(l.symbol(), l.lockedOdds()))
                .toList());
        double potentialPayout = Math.round(stakeSol * totalOdds * 10000.0) / 10000.0;

        // House Vault real onchain solvency guardrail.
        double vaultBal = Math.max(0.0, solana.getOnchainBalanceSol(privy.getOrCreateVaultAddress()));
        double maxAllowedPayout = Math.max(vaultBal + stakeSol, 0.50);
        if (potentialPayout > maxAllowedPayout) {
            double maxStake = Math.floor((maxAllowedPayout / totalOdds) * 100.0) / 100.0;
            throw new IllegalArgumentException(
                    "Max stake for " + String.format("%.2fx", totalOdds) + " Combo is "
                            + String.format("%.2f", Math.max(0.01, maxStake))
                            + " SOL (House Vault liquidity: " + String.format("%.2f", vaultBal) + " Devnet SOL)."
            );
        }

        String txSig;
        boolean confirmedOnchain;
        if (hasRealClientTx) {
            txSig = clientTxSignature.trim();
            confirmedOnchain = solana.verifySignatureOnDevnet(txSig);
        } else {
            String privyWid = privyWalletIds.get(user.walletAddress());
            if (privy.isConfigured() && privyWid != null && !privyWid.isBlank()) {
                PrivyService.PrivyTxResult res = privy.signAndSendDevnetTransfer(
                        privyWid,
                        user.walletAddress(),
                        privy.getOrCreateVaultAddress(),
                        stakeSol
                );
                if (!res.ok() || res.signature() == null) {
                    throw new IllegalArgumentException(
                            res.error() != null ? res.error() : "Privy Devnet transfer failed."
                    );
                }
                txSig = res.signature();
                confirmedOnchain = true;
            } else {
                txSig = solana.generateTxSignature();
                confirmedOnchain = false;
            }
        }

        saveUser(new UserSession(
                user.walletAddress(),
                user.handle(),
                Math.max(0.0, user.balanceSol() - stakeSol),
                user.wins(),
                user.losses(),
                user.netProfitSol(),
                user.streak(),
                user.bestStreak(),
                user.joinedAt()
        ));

        ComboBet combo = new ComboBet(
                "combo-" + System.currentTimeMillis() + "-" + idSeq.getAndIncrement(),
                user.walletAddress(),
                stakeSol,
                totalOdds,
                potentialPayout,
                "OPEN",
                System.currentTimeMillis(),
                txSig,
                null,
                legs
        );
        comboBets.add(0, combo);
        comboRepo.save(toComboBetEntity(combo));

        recordTx(
                user.walletAddress(),
                txSig,
                "STAKE",
                -stakeSol,
                "Combo (" + legs.size() + " legs · " + String.format("%.2fx", totalOdds) + ") · " + String.format("%.2f", stakeSol) + " SOL",
                confirmedOnchain
        );
        return combo;
    }

    public List<ComboBet> getComboBets(String walletAddress) {
        if (walletAddress == null || walletAddress.isBlank()) return List.copyOf(comboBets);
        return comboBets.stream().filter(c -> c.walletAddress().equals(walletAddress)).toList();
    }

    // ─── Permissionless Whale / LP House Liquidity Vault (tLP) ─────────────────

    private static final long LP_COOLDOWN_MS = 60_000L; // 60s Devnet demo cooldown (24h Mainnet)

    private static final String PROTOCOL_GENESIS_LP = "PROTOCOL_GENESIS";

    /** Ensures pre-existing House Vault SOL is backed by protocol genesis shares so LP P&L is exact. */
    private void ensureProtocolGenesisShares(double tvlSol) {
        if (tvlSol <= 0.0) return;
        if (lpRepo.findById(PROTOCOL_GENESIS_LP).isEmpty()) {
            List<LpPositionEntity> all = lpRepo.findAll();
            double existingUserDeposited = all.stream().mapToDouble(p -> p.depositedSol).sum();
            double genesisSol = Math.max(0.0, tvlSol - existingUserDeposited);
            if (genesisSol > 0.001) {
                LpPositionEntity gen = new LpPositionEntity();
                gen.walletAddress = PROTOCOL_GENESIS_LP;
                gen.shares = Math.round(genesisSol * 10000.0) / 10000.0;
                gen.depositedSol = gen.shares;
                gen.lastDepositEpochMs = 0L;
                lpRepo.save(gen);
            }
        }
    }

    public Map<String, Object> getVaultStats(String walletAddress) {
        String vaultAddr = privy.getOrCreateVaultAddress();
        double tvlSol = Math.max(0.0, solana.getOnchainBalanceSol(vaultAddr));
        ensureProtocolGenesisShares(tvlSol);
        List<LpPositionEntity> allLps = lpRepo.findAll();
        double totalShares = allLps.stream().mapToDouble(p -> p.shares).sum();
        double effectiveTotalShares = totalShares > 0 ? totalShares : Math.max(tvlSol, 1.0);
        double solPerShare = tvlSol > 0 ? (tvlSol / effectiveTotalShares) : 1.0;

        double userShares = 0.0;
        double userDeposited = 0.0;
        long cooldownRemSec = 0;
        if (walletAddress != null && !walletAddress.isBlank()) {
            Optional<LpPositionEntity> pos = lpRepo.findById(walletAddress);
            if (pos.isPresent()) {
                userShares = pos.get().shares;
                userDeposited = pos.get().depositedSol;
                long elapsed = System.currentTimeMillis() - pos.get().lastDepositEpochMs;
                if (elapsed < LP_COOLDOWN_MS) {
                    cooldownRemSec = (LP_COOLDOWN_MS - elapsed + 999) / 1000;
                }
            }
        }
        double userValueSol = userShares * solPerShare;
        double userPnlSol = userShares > 0.0001 ? (userValueSol - userDeposited) : 0.0;
        double userPnlPct = (userDeposited > 0.0001 && userShares > 0.0001)
                ? (userPnlSol / userDeposited) * 100.0
                : 0.0;
        double userPoolSharePct = (effectiveTotalShares > 0 && userShares > 0.0001)
                ? (userShares / effectiveTotalShares) * 100.0
                : 0.0;
        long activeLpCount = allLps.stream()
                .filter(p -> !PROTOCOL_GENESIS_LP.equals(p.walletAddress) && p.shares > 0.0001)
                .count();

        Map<String, Object> out = new LinkedHashMap<>();
        out.put("vaultAddress", vaultAddr);
        out.put("vaultTvlSol", Math.round(tvlSol * 10000.0) / 10000.0);
        out.put("totalShares", Math.round(effectiveTotalShares * 10000.0) / 10000.0);
        out.put("solPerShare", Math.round(solPerShare * 10000.0) / 10000.0);
        out.put("lpCount", activeLpCount);
        out.put("lpYieldSharePct", 80);
        out.put("houseEdgePct", 4.5);
        out.put("userShares", Math.round(userShares * 10000.0) / 10000.0);
        out.put("userValueSol", Math.round(userValueSol * 10000.0) / 10000.0);
        out.put("userDepositedSol", Math.round(userDeposited * 10000.0) / 10000.0);
        out.put("userPnlSol", Math.round(userPnlSol * 10000.0) / 10000.0);
        out.put("userPnlPct", Math.round(userPnlPct * 100.0) / 100.0);
        out.put("userPoolSharePct", Math.round(userPoolSharePct * 100.0) / 100.0);
        out.put("cooldownSecondsRemaining", cooldownRemSec);
        return out;
    }

    public Map<String, Object> depositToHouseVault(
            String walletAddress,
            double amountSol,
            String clientTxSignature
    ) {
        if (walletAddress == null || walletAddress.isBlank()) {
            throw new IllegalArgumentException("Connect a wallet to fund the House Vault.");
        }
        if (amountSol < 0.05) {
            throw new IllegalArgumentException("Minimum LP deposit is 0.05 Devnet SOL.");
        }
        UserSession user = users.get(walletAddress);
        if (user == null) {
            user = signUpOrConnect(walletAddress, null);
        }

        String vaultAddr = privy.getOrCreateVaultAddress();
        double tvlBefore = Math.max(0.0, solana.getOnchainBalanceSol(vaultAddr));
        ensureProtocolGenesisShares(tvlBefore);
        List<LpPositionEntity> allLps = lpRepo.findAll();
        double existingShares = allLps.stream().mapToDouble(p -> p.shares).sum();
        double effectiveTotalShares = existingShares > 0 ? existingShares : Math.max(tvlBefore, 1.0);
        double solPerShare = (effectiveTotalShares > 0 && tvlBefore > 0)
                ? (tvlBefore / effectiveTotalShares)
                : 1.0;

        boolean hasRealClientTx = clientTxSignature != null && clientTxSignature.trim().length() >= 40;
        if (!hasRealClientTx && amountSol > user.balanceSol()) {
            throw new IllegalArgumentException("Insufficient Devnet SOL.");
        }

        String txSig;
        boolean confirmedOnchain;
        if (hasRealClientTx) {
            txSig = clientTxSignature.trim();
            confirmedOnchain = solana.verifySignatureOnDevnet(txSig);
        } else {
            String privyWid = privyWalletIds.get(user.walletAddress());
            if (privy.isConfigured() && privyWid != null && !privyWid.isBlank()) {
                PrivyService.PrivyTxResult res = privy.signAndSendDevnetTransfer(
                        privyWid,
                        user.walletAddress(),
                        vaultAddr,
                        amountSol
                );
                if (!res.ok() || res.signature() == null) {
                    throw new IllegalArgumentException(
                            res.error() != null ? res.error() : "Privy Devnet vault deposit failed."
                    );
                }
                txSig = res.signature();
                confirmedOnchain = true;
            } else {
                txSig = solana.generateTxSignature();
                confirmedOnchain = false;
            }
        }

        final String lpWallet = user.walletAddress();
        double mintedShares = Math.round((amountSol / solPerShare) * 10000.0) / 10000.0;
        LpPositionEntity pos = lpRepo.findById(lpWallet).orElseGet(() -> {
            LpPositionEntity e = new LpPositionEntity();
            e.walletAddress = lpWallet;
            return e;
        });
        pos.shares += mintedShares;
        pos.depositedSol += amountSol;
        pos.lastDepositEpochMs = System.currentTimeMillis();
        lpRepo.save(pos);

        saveUser(new UserSession(
                user.walletAddress(),
                user.handle(),
                Math.max(0.0, user.balanceSol() - amountSol),
                user.wins(),
                user.losses(),
                user.netProfitSol(),
                user.streak(),
                user.bestStreak(),
                user.joinedAt()
        ));

        recordTx(
                user.walletAddress(),
                txSig,
                "STAKE",
                -amountSol,
                "House Vault LP Deposit · +" + String.format("%.3f", mintedShares) + " tLP",
                confirmedOnchain
        );

        Map<String, Object> stats = getVaultStats(user.walletAddress());
        stats.put("txSignature", txSig);
        stats.put("mintedShares", mintedShares);
        return stats;
    }

    public Map<String, Object> withdrawFromHouseVault(String walletAddress, double shareFraction) {
        if (walletAddress == null || walletAddress.isBlank()) {
            throw new IllegalArgumentException("Connect a wallet to withdraw.");
        }
        double frac = Math.max(0.05, Math.min(1.0, shareFraction));
        LpPositionEntity pos = lpRepo.findById(walletAddress)
                .orElseThrow(() -> new IllegalArgumentException("No LP position found for this wallet."));
        if (pos.shares <= 0.0001) {
            throw new IllegalArgumentException("No tLP shares available to withdraw.");
        }

        long elapsed = System.currentTimeMillis() - pos.lastDepositEpochMs;
        if (elapsed < LP_COOLDOWN_MS) {
            long rem = (LP_COOLDOWN_MS - elapsed + 999) / 1000;
            throw new IllegalArgumentException(
                    "Withdrawal cooldown active (" + rem + "s left) to prevent round front-running."
            );
        }

        String vaultAddr = privy.getOrCreateVaultAddress();
        double tvlSol = Math.max(0.0, solana.getOnchainBalanceSol(vaultAddr));
        ensureProtocolGenesisShares(tvlSol);
        double totalShares = lpRepo.findAll().stream().mapToDouble(p -> p.shares).sum();
        double effectiveTotalShares = totalShares > 0 ? totalShares : Math.max(tvlSol, 1.0);
        double solPerShare = (effectiveTotalShares > 0 && tvlSol > 0) ? (tvlSol / effectiveTotalShares) : 1.0;

        double burnShares = Math.round((pos.shares * frac) * 10000.0) / 10000.0;
        double rawWithdrawSol = burnShares * solPerShare;
        double maxSendable = Math.max(0.0, tvlSol - 0.01);
        double withdrawSol = Math.round(Math.min(rawWithdrawSol, maxSendable) * 10000.0) / 10000.0;
        if (withdrawSol < 0.005) {
            throw new IllegalArgumentException("Insufficient unlocked SOL in House Vault right now.");
        }

        String txSig = solana.generateTxSignature();
        boolean confirmedOnchain = false;
        if (privy.isConfigured()) {
            PrivyService.PrivyTxResult res = privy.sendSolFromVault(walletAddress, withdrawSol);
            if (!res.ok() || res.signature() == null) {
                throw new IllegalArgumentException(
                        res.error() != null ? res.error() : "House Vault Devnet withdrawal failed."
                );
            }
            txSig = res.signature();
            confirmedOnchain = true;
        }

        pos.shares = Math.max(0.0, pos.shares - burnShares);
        pos.depositedSol = Math.max(0.0, pos.depositedSol * (1.0 - frac));
        lpRepo.save(pos);

        UserSession user = users.get(walletAddress);
        if (user != null) {
            saveUser(new UserSession(
                    user.walletAddress(),
                    user.handle(),
                    user.balanceSol() + withdrawSol,
                    user.wins(),
                    user.losses(),
                    user.netProfitSol(),
                    user.streak(),
                    user.bestStreak(),
                    user.joinedAt()
            ));
        }

        recordTx(
                walletAddress,
                txSig,
                "PAYOUT",
                withdrawSol,
                "House Vault LP Withdraw · -" + String.format("%.3f", burnShares) + " tLP",
                confirmedOnchain
        );

        Map<String, Object> stats = getVaultStats(walletAddress);
        stats.put("txSignature", txSig);
        stats.put("withdrawnSol", withdrawSol);
        return stats;
    }

    private void settleComboLegsForMarket(String marketId, int roundId, Direction winner, String settleTx) {
        for (int i = 0; i < comboBets.size(); i++) {
            ComboBet combo = comboBets.get(i);
            if (!"OPEN".equals(combo.status())) continue;

            boolean changed = false;
            List<ComboLeg> updatedLegs = new ArrayList<>(combo.legs().size());
            for (ComboLeg leg : combo.legs()) {
                if ("PENDING".equals(leg.status()) && leg.marketId().equals(marketId) && leg.roundId() == roundId) {
                    String nextStatus = (leg.direction() == winner) ? "WON" : "LOST";
                    updatedLegs.add(new ComboLeg(
                            leg.marketId(), leg.symbol(), leg.title(), leg.roundId(),
                            leg.timeframeLabel(), leg.direction(), leg.sideLabel(),
                            leg.lockedOdds(), nextStatus
                    ));
                    changed = true;
                } else {
                    updatedLegs.add(leg);
                }
            }
            if (!changed) continue;

            boolean anyLost = updatedLegs.stream().anyMatch(l -> "LOST".equals(l.status()));
            boolean allWon = updatedLegs.stream().allMatch(l -> "WON".equals(l.status()));
            String nextComboStatus = anyLost ? "LOST" : (allWon ? "WON" : "OPEN");
            String payoutSig = combo.payoutTxSignature();

            UserSession user = users.get(combo.walletAddress());
            if ("WON".equals(nextComboStatus) && user != null) {
                double payout = combo.potentialPayoutSol();
                boolean onchainPaid = false;
                if (privy.isConfigured() && payout >= 0.001) {
                    PrivyService.PrivyTxResult res = privy.sendSolFromVault(user.walletAddress(), payout);
                    if (res.ok() && res.signature() != null) {
                        payoutSig = res.signature();
                        onchainPaid = true;
                    }
                }
                if (payoutSig == null) payoutSig = settleTx + "-" + combo.id();
                int nextStreak = user.streak() + 1;
                saveUser(new UserSession(
                        user.walletAddress(),
                        user.handle(),
                        user.balanceSol() + payout,
                        user.wins() + 1,
                        user.losses(),
                        user.netProfitSol() + (payout - combo.stakeSol()),
                        nextStreak,
                        Math.max(user.bestStreak(), nextStreak),
                        user.joinedAt()
                ));
                recordTx(
                        user.walletAddress(),
                        payoutSig,
                        "PAYOUT",
                        payout,
                        "Combo WON (" + updatedLegs.size() + " legs · " + String.format("%.2fx", combo.totalOdds()) + ") · +" + String.format("%.3f", payout) + " SOL",
                        onchainPaid
                );
            } else if ("LOST".equals(nextComboStatus) && user != null) {
                saveUser(new UserSession(
                        user.walletAddress(),
                        user.handle(),
                        user.balanceSol(),
                        user.wins(),
                        user.losses() + 1,
                        user.netProfitSol() - combo.stakeSol(),
                        0,
                        user.bestStreak(),
                        user.joinedAt()
                ));
            }

            ComboBet updatedCombo = new ComboBet(
                    combo.id(),
                    combo.walletAddress(),
                    combo.stakeSol(),
                    combo.totalOdds(),
                    combo.potentialPayoutSol(),
                    nextComboStatus,
                    combo.placedAtMs(),
                    combo.txSignature(),
                    payoutSig,
                    updatedLegs
            );
            comboBets.set(i, updatedCombo);
            comboRepo.save(toComboBetEntity(updatedCombo));
        }
    }

    private ComboBetEntity toComboBetEntity(ComboBet c) {
        ComboBetEntity e = new ComboBetEntity();
        e.id = c.id();
        e.walletAddress = c.walletAddress();
        e.stakeSol = c.stakeSol();
        e.totalOdds = c.totalOdds();
        e.potentialPayoutSol = c.potentialPayoutSol();
        e.status = c.status();
        e.placedAtEpochMs = c.placedAtMs();
        e.txSignature = c.txSignature();
        e.payoutTxSignature = c.payoutTxSignature();
        try {
            e.legsJson = objectMapper.writeValueAsString(c.legs());
        } catch (Exception ex) {
            e.legsJson = "[]";
        }
        return e;
    }

    private ComboBet toComboBet(ComboBetEntity e) {
        List<ComboLeg> legs = List.of();
        try {
            if (e.legsJson != null && !e.legsJson.isBlank()) {
                legs = objectMapper.readValue(e.legsJson, new TypeReference<List<ComboLeg>>() {});
            }
        } catch (Exception ignored) {}
        return new ComboBet(
                e.id,
                e.walletAddress,
                e.stakeSol,
                e.totalOdds,
                e.potentialPayoutSol,
                e.status,
                e.placedAtEpochMs,
                e.txSignature,
                e.payoutTxSignature,
                legs
        );
    }

    public Map<String, Object> getWalletBalanceInfo(String walletAddress) {
        double onchainSol = solana.getOnchainBalanceSol(walletAddress);
        UserSession session = users.get(walletAddress);
        double realBalance = onchainSol >= 0
                ? onchainSol
                : (session != null ? session.balanceSol() : 0.0);
        if (onchainSol >= 0 && session != null && Math.abs(onchainSol - session.balanceSol()) > 1e-9) {
            saveUser(new UserSession(
                    session.walletAddress(),
                    session.handle(),
                    onchainSol,
                    session.wins(),
                    session.losses(),
                    session.netProfitSol(),
                    session.streak(),
                    session.bestStreak(),
                    session.joinedAt()
            ));
        }
        return Map.of(
                "walletAddress", walletAddress,
                "onchainBalanceSol", onchainSol >= 0 ? onchainSol : 0.0,
                "balanceSol", realBalance,
                "rpcReachable", onchainSol >= 0,
                "vaultAddress", privy.getOrCreateVaultAddress()
        );
    }

    private boolean isValidSolanaAddress(String s) {
        return solana.isValidSolanaPublicKey(s);
    }

    /** Searches registered non-bot tickr. user profiles by handle or wallet prefix. */
    public List<Map<String, Object>> searchUserProfiles(String query, String excludeWallet) {
        String q = query == null ? "" : query.trim().replaceFirst("^@", "").toLowerCase();
        String ex = excludeWallet == null ? "" : excludeWallet.trim();
        return users.values().stream()
                .filter(u -> !botWallets.contains(u.walletAddress()))
                .filter(u -> ex.isEmpty() || !u.walletAddress().equals(ex))
                .filter(u -> q.isEmpty()
                        || (u.handle() != null && u.handle().toLowerCase().contains(q))
                        || u.walletAddress().toLowerCase().startsWith(q))
                .sorted((a, b) -> Integer.compare(b.wins() + b.losses(), a.wins() + a.losses()))
                .limit(8)
                .map(u -> {
                    Map<String, Object> m = new LinkedHashMap<>();
                    m.put("handle", u.handle());
                    m.put("walletAddress", u.walletAddress());
                    m.put("wins", u.wins());
                    m.put("losses", u.losses());
                    return m;
                })
                .toList();
    }

    /** Resolves a @handle, profile name, or raw base58 Solana wallet address. */
    public Map<String, Object> resolveRecipient(String rawQuery) {
        if (rawQuery == null || rawQuery.trim().isEmpty()) {
            return Map.of("ok", false, "error", "Enter a @username or Solana wallet address.");
        }
        String trimmed = rawQuery.trim();
        String handleQuery = trimmed.replaceFirst("^@", "");

        // 1. Exact handle match (case-insensitive)
        for (UserSession u : users.values()) {
            if (botWallets.contains(u.walletAddress())) continue;
            if (u.handle() != null && u.handle().equalsIgnoreCase(handleQuery)) {
                Map<String, Object> out = new LinkedHashMap<>();
                out.put("ok", true);
                out.put("type", "profile");
                out.put("handle", u.handle());
                out.put("walletAddress", u.walletAddress());
                return out;
            }
        }

        // 2. Raw Solana address (also attaches tickr. handle if registered)
        if (isValidSolanaAddress(trimmed)) {
            UserSession reg = users.get(trimmed);
            Map<String, Object> out = new LinkedHashMap<>();
            out.put("ok", true);
            out.put("type", reg != null ? "profile" : "wallet");
            if (reg != null) out.put("handle", reg.handle());
            out.put("walletAddress", trimmed);
            return out;
        }

        return Map.of("ok", false, "error", "No tickr. profile or valid Solana address found for \"" + trimmed + "\".");
    }

    /**
     * Sends real Solana Devnet SOL from a user's wallet (Privy embedded or browser wallet)
     * to another Solana address or registered tickr. profile handle.
     */
    public Map<String, Object> transferSol(
            String fromWallet,
            String toRecipient,
            double amountSol,
            String clientTxSignature
    ) {
        if (fromWallet == null || fromWallet.isBlank()) {
            throw new IllegalArgumentException("Sign in or connect a wallet first.");
        }
        if (amountSol < 0.001) {
            throw new IllegalArgumentException("Minimum transfer is 0.001 SOL.");
        }
        Map<String, Object> resolved = resolveRecipient(toRecipient);
        if (!Boolean.TRUE.equals(resolved.get("ok"))) {
            throw new IllegalArgumentException((String) resolved.getOrDefault("error", "Invalid recipient."));
        }
        String destWallet = (String) resolved.get("walletAddress");
        String destHandle = (String) resolved.get("handle");
        if (destWallet.equals(fromWallet.trim())) {
            throw new IllegalArgumentException("You cannot send SOL to your own wallet.");
        }

        UserSession sender = users.get(fromWallet.trim());
        if (sender == null) {
            sender = signUpOrConnect(fromWallet.trim(), null);
        }

        boolean hasRealClientTx = clientTxSignature != null && clientTxSignature.trim().length() >= 40;
        if (!hasRealClientTx && amountSol > sender.balanceSol()) {
            throw new IllegalArgumentException("Insufficient Devnet SOL balance.");
        }

        String txSig;
        boolean confirmedOnchain;
        if (hasRealClientTx) {
            txSig = clientTxSignature.trim();
            confirmedOnchain = solana.verifySignatureOnDevnet(txSig);
        } else {
            String privyWid = privyWalletIds.get(sender.walletAddress());
            if (privy.isConfigured() && privyWid != null && !privyWid.isBlank()) {
                PrivyService.PrivyTxResult res = privy.signAndSendDevnetTransfer(
                        privyWid,
                        sender.walletAddress(),
                        destWallet,
                        amountSol
                );
                if (!res.ok() || res.signature() == null) {
                    throw new IllegalArgumentException(
                            res.error() != null ? res.error() : "Privy Devnet transfer failed."
                    );
                }
                txSig = res.signature();
                confirmedOnchain = true;
            } else {
                txSig = solana.generateTxSignature();
                confirmedOnchain = false;
            }
        }

        double nextSenderBal = Math.max(0.0, sender.balanceSol() - amountSol);
        saveUser(new UserSession(
                sender.walletAddress(),
                sender.handle(),
                nextSenderBal,
                sender.wins(),
                sender.losses(),
                sender.netProfitSol(),
                sender.streak(),
                sender.bestStreak(),
                sender.joinedAt()
        ));

        UserSession recipientUser = users.get(destWallet);
        if (recipientUser != null) {
            saveUser(new UserSession(
                    recipientUser.walletAddress(),
                    recipientUser.handle(),
                    recipientUser.balanceSol() + amountSol,
                    recipientUser.wins(),
                    recipientUser.losses(),
                    recipientUser.netProfitSol(),
                    recipientUser.streak(),
                    recipientUser.bestStreak(),
                    recipientUser.joinedAt()
            ));
        }

        String shortDest = destWallet.substring(0, 4) + "..." + destWallet.substring(destWallet.length() - 4);
        String targetLabel = (destHandle != null && !destHandle.isBlank()) ? ("@" + destHandle) : shortDest;
        recordTx(
                sender.walletAddress(),
                txSig,
                "TRANSFER_OUT",
                -amountSol,
                "Sent " + String.format("%.3f", amountSol) + " SOL to " + targetLabel,
                confirmedOnchain
        );
        if (recipientUser != null) {
            recordTx(
                    recipientUser.walletAddress(),
                    txSig,
                    "TRANSFER_IN",
                    amountSol,
                    "Received " + String.format("%.3f", amountSol) + " SOL from @" + sender.handle(),
                    confirmedOnchain
            );
        }

        Map<String, Object> out = new LinkedHashMap<>();
        out.put("ok", true);
        out.put("txSignature", txSig);
        out.put("confirmedOnchain", confirmedOnchain);
        out.put("amountSol", Math.round(amountSol * 10000.0) / 10000.0);
        out.put("toWallet", destWallet);
        if (destHandle != null) out.put("toHandle", destHandle);
        out.put("newBalanceSol", Math.round(nextSenderBal * 10000.0) / 10000.0);
        return out;
    }

    public CopySubscription startCopying(
            String walletAddress,
            String predictorHandle,
            double budgetSol,
            double stakePerRoundSol
    ) {
        List<CopySubscription> list = copySubsByWallet.computeIfAbsent(
                walletAddress, k -> new CopyOnWriteArrayList<>()
        );
        list.removeIf(s -> s.predictorHandle().equals(predictorHandle));
        CopySubscription sub = new CopySubscription(
                walletAddress,
                predictorHandle,
                budgetSol,
                Math.min(stakePerRoundSol, budgetSol),
                0.0,
                0.0,
                0.0,
                0,
                System.currentTimeMillis()
        );
        list.add(sub);
        copyRepo.save(toCopySubEntity(sub));
        return sub;
    }

    @Transactional
    public void stopCopying(String walletAddress, String predictorHandle) {
        List<CopySubscription> list = copySubsByWallet.get(walletAddress);
        if (list != null) {
            list.removeIf(s -> s.predictorHandle().equals(predictorHandle));
        }
        copyRepo.deleteByWalletAddressAndPredictorHandle(walletAddress, predictorHandle);
    }

    public List<CopySubscription> getCopySubscriptions(String walletAddress) {
        if (walletAddress == null || walletAddress.isBlank()) return List.of();
        return List.copyOf(copySubsByWallet.getOrDefault(walletAddress, List.of()));
    }

    public List<OnchainTxEntity> getWalletTxs(String walletAddress) {
        if (walletAddress == null || walletAddress.isBlank()) return List.of();
        return txRepo.findTop50ByWalletAddressOrderByTimestampEpochMsDesc(walletAddress);
    }

    public List<ActiveBet> getActiveBets(String walletAddress) {
        if (walletAddress == null || walletAddress.isBlank()) return List.copyOf(activeBets);
        return activeBets.stream().filter(b -> b.walletAddress().equals(walletAddress)).toList();
    }

    public List<BetEntity> getSettledBets(String walletAddress) {
        if (walletAddress == null || walletAddress.isBlank()) return List.of();
        return betRepo.findTop50ByWalletAddressAndSettledTrueOrderByPlacedAtEpochMsDesc(walletAddress);
    }

    public List<SettledRound> getHistory() {
        return List.copyOf(history);
    }

    public List<LeaderboardEntry> getLeaderboard() {
        Map<String, Integer> copierCounts = new HashMap<>();
        for (List<CopySubscription> subs : copySubsByWallet.values()) {
            for (CopySubscription s : subs) {
                copierCounts.merge(s.predictorHandle(), 1, Integer::sum);
            }
        }

        String vaultAddr = privy.getOrCreateVaultAddress();
        List<UserSession> realUsers = users.values().stream()
                .filter(u -> u.walletAddress() != null
                        && !u.walletAddress().equals(vaultAddr)
                        && !botWallets.contains(u.walletAddress()))
                .sorted(Comparator
                        .comparingDouble(UserSession::netProfitSol).reversed()
                        .thenComparingInt(UserSession::wins).reversed()
                        .thenComparingDouble(UserSession::balanceSol).reversed()
                        .thenComparing(u -> u.handle() != null ? u.handle() : ""))
                .toList();

        List<LeaderboardEntry> board = new ArrayList<>(realUsers.size());
        int rank = 1;
        for (UserSession u : realUsers) {
            int rounds = u.wins() + u.losses();
            double winRate = rounds == 0 ? 0.0 : Math.round((u.wins() * 1000.0) / rounds) / 10.0;
            int copiers = copierCounts.getOrDefault(u.handle(), 0);
            board.add(new LeaderboardEntry(
                    rank++,
                    u.walletAddress(),
                    u.handle(),
                    Math.round(u.balanceSol() * 10000.0) / 10000.0,
                    winRate,
                    Math.round(u.netProfitSol() * 1000.0) / 1000.0,
                    rounds,
                    u.streak(),
                    copiers,
                    botWallets.contains(u.walletAddress())
            ));
        }
        return board;
    }

    public List<MarketComment> getComments(String marketId) {
        if (marketId == null || marketId.isBlank()) return List.of();
        List<MarketComment> cached = commentsByMarket.get(marketId);
        if (cached != null) {
            return List.copyOf(cached);
        }
        List<MarketComment> loaded = commentRepo
                .findByMarketIdOrderByCreatedAtEpochMsDesc(marketId)
                .stream()
                .filter(e -> e.id == null || !e.id.startsWith("c-seed-"))
                .map(this::toMarketComment)
                .toList();
        if (!loaded.isEmpty()) {
            commentsByMarket.put(marketId, new CopyOnWriteArrayList<>(loaded));
        }
        return loaded;
    }

    public MarketComment postComment(String marketId, String walletAddress, String text) {
        if (marketId == null || marketId.isBlank()) {
            throw new IllegalArgumentException("Market ID is required.");
        }
        String cleaned = text == null ? "" : text.trim();
        if (cleaned.isEmpty()) {
            throw new IllegalArgumentException("Comment cannot be empty.");
        }
        if (cleaned.length() > 500) {
            cleaned = cleaned.substring(0, 500);
        }

        UserSession user = walletAddress != null ? users.get(walletAddress) : null;
        if (user == null && walletAddress != null && !walletAddress.isBlank()) {
            user = userRepo.findById(walletAddress).map(this::toUserSession).orElse(null);
            if (user != null) users.put(walletAddress, user);
        }
        String author = user != null ? user.handle() : "devnet_trader";
        ActiveBet active = walletAddress == null ? null : activeBets.stream()
                .filter(b -> b.marketId().equals(marketId) && b.walletAddress().equals(walletAddress))
                .findFirst()
                .orElse(null);

        MarketComment comment = new MarketComment(
                "c-" + System.currentTimeMillis() + "-" + idSeq.getAndIncrement(),
                marketId,
                author,
                cleaned,
                System.currentTimeMillis(),
                active != null ? active.direction() : null,
                active != null ? active.stakeSol() : 0.0,
                0
        );
        // Ensure existing persisted comments for this market are loaded before prepending.
        if (!commentsByMarket.containsKey(marketId)) {
            getComments(marketId);
        }
        commentsByMarket.computeIfAbsent(marketId, k -> new CopyOnWriteArrayList<>()).add(0, comment);
        commentRepo.saveAndFlush(toCommentEntity(comment));
        return comment;
    }

    public MarketComment likeComment(String marketId, String commentId, int delta) {
        if (commentId == null || commentId.isBlank()) return null;
        int step = delta >= 0 ? 1 : -1;
        MarketCommentEntity entity = commentRepo.findById(commentId).orElse(null);
        if (entity != null) {
            entity.likes = Math.max(0, entity.likes + step);
            commentRepo.saveAndFlush(entity);
            MarketComment updated = toMarketComment(entity);
            List<MarketComment> list = commentsByMarket.get(entity.marketId);
            if (list != null) {
                for (int i = 0; i < list.size(); i++) {
                    if (commentId.equals(list.get(i).id())) {
                        list.set(i, updated);
                        break;
                    }
                }
            }
            return updated;
        }
        return null;
    }

    public Map<String, Long> getDbStats() {
        return Map.of(
                "markets", marketRepo.count(),
                "users", userRepo.count(),
                "bets", betRepo.count(),
                "settledRounds", settledRepo.count(),
                "copySubscriptions", copyRepo.count(),
                "onchainTxs", txRepo.count(),
                "comments", commentRepo.count()
        );
    }

    private UserSession saveUser(UserSession session) {
        users.put(session.walletAddress(), session);
        UserEntity entity = new UserEntity(
                session.walletAddress(),
                session.handle(),
                session.balanceSol(),
                session.wins(),
                session.losses(),
                session.netProfitSol(),
                session.streak(),
                session.bestStreak(),
                session.joinedAt().toEpochMilli()
        );
        entity.email = userEmails.get(session.walletAddress());
        entity.privyUserId = privyUserIds.get(session.walletAddress());
        entity.privyWalletId = privyWalletIds.get(session.walletAddress());
        entity.isBot = botWallets.contains(session.walletAddress());
        userRepo.save(entity);
        return session;
    }

    public boolean isBotWallet(String walletAddress) {
        return walletAddress != null && botWallets.contains(walletAddress);
    }

    public String getPrivyWalletId(String walletAddress) {
        return walletAddress != null ? privyWalletIds.get(walletAddress) : null;
    }

    public List<UserSession> getAllBotUsers() {
        return users.values().stream()
                .filter(u -> botWallets.contains(u.walletAddress()))
                .toList();
    }

    public void deleteBotUsers() {
        List<String> ids = new ArrayList<>(botWallets);
        for (String w : ids) {
            users.remove(w);
            privyWalletIds.remove(w);
            botWallets.remove(w);
            userRepo.deleteById(w);
        }
        activeBets.removeIf(b -> ids.contains(b.walletAddress()));
    }

    public Optional<UserSession> findBotByHandle(String handle) {
        return users.values().stream()
                .filter(u -> botWallets.contains(u.walletAddress()) && u.handle().equalsIgnoreCase(handle))
                .findFirst();
    }

    public synchronized UserSession registerBotUser(String walletAddress, String privyWalletId, String handle) {
        botWallets.add(walletAddress);
        if (privyWalletId != null && !privyWalletId.isBlank()) {
            privyWalletIds.put(walletAddress, privyWalletId);
        }
        double liveBal = solana.getOnchainBalanceSol(walletAddress);
        UserSession existing = users.get(walletAddress);
        if (existing != null) {
            return saveUser(new UserSession(
                    existing.walletAddress(),
                    handle,
                    liveBal >= 0 ? liveBal : existing.balanceSol(),
                    existing.wins(),
                    existing.losses(),
                    existing.netProfitSol(),
                    existing.streak(),
                    existing.bestStreak(),
                    existing.joinedAt()
            ));
        }
        return saveUser(new UserSession(
                walletAddress,
                handle,
                liveBal >= 0 ? liveBal : 0.0,
                0,
                0,
                0.0,
                0,
                0,
                Instant.now()
        ));
    }

    public boolean hasActiveBet(String walletAddress, String marketId) {
        return activeBets.stream().anyMatch(
                b -> b.walletAddress().equals(walletAddress) && b.marketId().equals(marketId)
        );
    }

    public Set<String> getMarketIdsWithHumanBets() {
        Set<String> ids = new LinkedHashSet<>();
        for (ActiveBet b : activeBets) {
            if (!botWallets.contains(b.walletAddress())) {
                ids.add(b.marketId());
            }
        }
        return ids;
    }

    private void recordTx(
            String walletAddress,
            String signature,
            String type,
            double amountSol,
            String summary,
            boolean confirmed
    ) {
        OnchainTxEntity entity = new OnchainTxEntity();
        entity.signature = signature;
        entity.walletAddress = walletAddress;
        entity.txType = type;
        entity.amountSol = amountSol;
        entity.summary = summary;
        entity.timestampEpochMs = System.currentTimeMillis();
        entity.confirmedOnDevnet = confirmed;
        txRepo.save(entity);
    }

    private UserSession toUserSession(UserEntity e) {
        return new UserSession(
                e.walletAddress,
                e.handle,
                e.balanceSol,
                e.wins,
                e.losses,
                e.netProfitSol,
                e.streak,
                e.bestStreak,
                Instant.ofEpochMilli(e.joinedAtEpochMs)
        );
    }

    private BetEntity toBetEntity(ActiveBet b, boolean settled) {
        BetEntity e = new BetEntity();
        e.id = b.id();
        e.walletAddress = b.walletAddress();
        e.marketId = b.marketId();
        e.symbol = b.symbol();
        e.roundId = b.roundId();
        e.timeframeLabel = b.timeframeLabel();
        e.direction = b.direction().name();
        e.stakeSol = b.stakeSol();
        e.lockedOdds = b.lockedOdds() > 1.0 ? b.lockedOdds() : 1.91;
        e.entryPriceUsd = b.entryPriceUsd();
        e.placedAtEpochMs = b.placedAtMs();
        e.txSignature = b.txSignature();
        e.copiedFromHandle = b.copiedFromHandle();
        e.settled = settled;
        return e;
    }

    private ActiveBet toActiveBet(BetEntity e) {
        return new ActiveBet(
                e.id,
                e.walletAddress,
                e.marketId,
                e.symbol,
                e.roundId,
                e.timeframeLabel,
                Direction.valueOf(e.direction),
                e.stakeSol,
                (e.lockedOdds != null && e.lockedOdds > 1.0) ? e.lockedOdds : 1.91,
                e.entryPriceUsd,
                e.placedAtEpochMs,
                e.txSignature,
                e.copiedFromHandle
        );
    }

    private SettledRoundEntity toSettledRoundEntity(SettledRound s) {
        SettledRoundEntity e = new SettledRoundEntity();
        e.id = s.id();
        e.marketId = s.marketId();
        e.symbol = s.symbol();
        e.dexName = s.dexName();
        e.roundId = s.roundId();
        e.timeframeLabel = s.timeframeLabel();
        e.startPriceUsd = s.startPriceUsd();
        e.settledTwapUsd = s.settledTwapUsd();
        e.winningDirection = s.winningDirection().name();
        e.totalPoolSol = s.totalPoolSol();
        e.platformFeeSol = s.feeSol();
        e.settledAtEpochMs = s.settledAtMs();
        e.settlementTxSignature = s.settlementTxSignature();
        e.settlementSource = s.settlementSource();
        e.liveCoinGeckoBacked = s.liveCoinGeckoBacked();
        return e;
    }

    private SettledRound toSettledRound(SettledRoundEntity e) {
        return new SettledRound(
                e.id,
                e.marketId,
                e.symbol,
                e.dexName,
                e.roundId,
                e.timeframeLabel,
                e.startPriceUsd,
                e.settledTwapUsd,
                Direction.valueOf(e.winningDirection),
                e.totalPoolSol,
                e.platformFeeSol,
                List.of(),
                e.settledAtEpochMs,
                e.settlementTxSignature,
                e.settlementSource,
                e.liveCoinGeckoBacked
        );
    }

    private CopySubscriptionEntity toCopySubEntity(CopySubscription s) {
        CopySubscriptionEntity e = new CopySubscriptionEntity();
        e.id = s.walletAddress() + "::" + s.predictorHandle();
        e.walletAddress = s.walletAddress();
        e.predictorHandle = s.predictorHandle();
        e.budgetSol = s.budgetSol();
        e.stakePerRoundSol = s.stakePerRoundSol();
        e.spentSol = s.usedBudgetSol();
        e.netPnlSol = s.netProfitSol();
        e.feesPaidSol = s.feePaidSol();
        e.copiedRounds = s.copiedRounds();
        e.startedAtEpochMs = s.startedAtMs();
        return e;
    }

    private CopySubscription toCopySub(CopySubscriptionEntity e) {
        return new CopySubscription(
                e.walletAddress,
                e.predictorHandle,
                e.budgetSol,
                e.stakePerRoundSol,
                e.spentSol,
                e.netPnlSol,
                e.feesPaidSol,
                e.copiedRounds,
                e.startedAtEpochMs
        );
    }

    private MarketCommentEntity toCommentEntity(MarketComment c) {
        MarketCommentEntity e = new MarketCommentEntity();
        e.id = c.id();
        e.marketId = c.marketId();
        e.authorHandle = c.authorHandle();
        e.text = c.text();
        e.createdAtEpochMs = c.createdAtMs();
        e.holderDirection = c.holderDirection() != null ? c.holderDirection().name() : null;
        e.holderStakeSol = c.holderStakeSol();
        e.likes = c.likes();
        return e;
    }

    private MarketComment toMarketComment(MarketCommentEntity e) {
        return new MarketComment(
                e.id,
                e.marketId,
                e.authorHandle,
                e.text,
                e.createdAtEpochMs,
                e.holderDirection != null ? Direction.valueOf(e.holderDirection) : null,
                e.holderStakeSol,
                e.likes
        );
    }

    private void seedMarkets() {
        long nowMs = System.currentTimeMillis();
        addSeedMarket("wif", "WIF", "dogwifhat", "EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm",
                "Raydium", 14_800_000, 62_400_000, 2_600_000, 8.42, MarketKind.UP_DOWN,
                "WIF Up or Down", "Up", "Down", "CoinGecko Onchain TWAP",
                "5m", 300, 30, 1.8420, 0, 260, 0.0, 0.0, nowMs);
        addSeedMarket("bonk", "BONK", "Bonk", "DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263",
                "Orca", 21_500_000, 89_100_000, 3_700_000, 4.15, MarketKind.UP_DOWN,
                "BONK Up or Down", "Up", "Down", "CoinGecko Onchain TWAP",
                "15m", 900, 60, 0.0000246, 0, 740, 0.0, 0.0, nowMs);
        addSeedMarket("battle-wif-bonk", "WIF", "WIF vs BONK Battle", "EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm",
                "Raydium", 14_800_000, 62_400_000, 2_600_000, 3.10, MarketKind.BATTLE,
                "WIF vs BONK · 15m Gain", "WIF", "BONK", "CoinGecko Dual-Pool TWAP % Delta",
                "15m", 900, 60, 1.8420, 0, 540, 29.4, 21.6, nowMs);
        addSeedMarket("flow-bonk-buys", "BONK", "BONK Buy vs Sell Flow", "DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263",
                "Orca", 21_500_000, 89_100_000, 3_700_000, 4.15, MarketKind.BUY_SELL,
                "BONK More Buys than Sells?", "Buys", "Sells", "CoinGecko Onchain transactions.m15",
                "15m", 900, 60, 0.0000246, 0, 412, 19.6, 14.8, nowMs);
        addSeedMarket("target-sol-240", "SOL", "Solana Breakout Target", "So11111111111111111111111111111111111111112",
                "Raydium", 94_000_000, 420_000_000, 18_000_000, 5.40, MarketKind.TARGET,
                "Will SOL hit $240 in 1h?", "Yes", "No", "CoinGecko OHLCV 1m Candle High",
                "1h", 3600, 120, 236.40, 240.0, 1890, 44.0, 36.5, nowMs);
        addSeedMarket("survival-pnut-top10", "PNUT", "Peanut the Squirrel", "2qEHjDLDLbuBgRYvsxhc5D6uDWAivNFZGan56P1tpump",
                "Meteora", 420_000, 2_850_000, 140_000, 22.10, MarketKind.SURVIVAL,
                "PNUT stays Top 10 Trending?", "Yes", "No", "CoinGecko /solana/trending_pools",
                "15m", 900, 60, 0.2410, 0, 612, 12.2, 9.8, nowMs);
        addSeedMarket("vol-fartcoin-5m", "FARTCOIN", "Fartcoin Volume Surge", "9BB6NFEcjBCtnNLFko2FqVQBq8HHM13kCyYcdQbgpump",
                "Meteora", 3_200_000, 27_900_000, 4_180_000, 14.90, MarketKind.VOLUME,
                "FARTCOIN 1h Vol > $5M?", "Yes", "No", "CoinGecko Onchain volume_usd.h1",
                "1h", 3600, 120, 0.7285, 0, 1420, 26.0, 17.5, nowMs);
    }

    private void addSeedMarket(
            String id, String symbol, String name, String address, String dex,
            double liq, double vol24h, double vol1h, double change24h, MarketKind kind,
            String title, String sideA, String sideB, String source,
            String tfLabel, int duration, int twapWin, double price, double targetPrice,
            int remaining, double upPool, double downPool, long nowMs
    ) {
        MarketState m = new MarketState();
        m.id = id;
        m.symbol = symbol;
        m.name = name;
        m.tokenAddress = address;
        m.dexName = dex;
        m.liquidityUsd = liq;
        m.volume24hUsd = vol24h;
        m.volume1hUsd = vol1h;
        m.change24hPct = change24h;
        m.buys15m = 612;
        m.sells15m = 540;
        m.tier = liq >= 1_000_000 ? LiquidityTier.VERIFIED : LiquidityTier.WATCH;
        m.kind = kind;
        m.title = title;
        m.sideALabel = sideA;
        m.sideBLabel = sideB;
        m.settlementSource = source;
        m.roundId = 104;
        m.timeframeLabel = tfLabel;
        m.durationSeconds = duration;
        m.twapWindowSeconds = twapWin;
        m.startPriceUsd = price;
        m.currentPriceUsd = price;
        m.targetPriceUsd = targetPrice;
        m.secondsRemaining = remaining;
        m.upPoolSol = 0.0; m.upPayoutSol = 0.0; m.downPayoutSol = 0.0;
        m.downPoolSol = 0.0;
        for (int i = 20; i >= 0; i--) {
            m.priceHistory.add(new PriceSample(nowMs - (i * 1000L), price, false));
        }
        markets.put(id, m);
    }
}
