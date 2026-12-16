package com.tickr.controller;

import com.tickr.model.TickrModels.*;
import com.tickr.persistence.BetEntity;
import com.tickr.persistence.OnchainTxEntity;
import com.tickr.service.BotMarketMakerService;
import com.tickr.service.CoinGeckoService;
import com.tickr.service.MarketEngineService;
import com.tickr.service.PrivyService;
import com.tickr.service.SolanaDevnetService;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.client.RestTemplate;

import java.net.URI;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.TimeUnit;

@RestController
@RequestMapping("/api")
@CrossOrigin(origins = "*")
public class TickrController {

    private final MarketEngineService engine;
    private final CoinGeckoService coinGecko;
    private final SolanaDevnetService solana;
    private final PrivyService privy;
    private final BotMarketMakerService botService;
    private final RestTemplate iconClient = new RestTemplate();
    private record CachedIcon(byte[] bytes, MediaType contentType) {}
    private final Map<String, CachedIcon> iconCache = new ConcurrentHashMap<>();

    public TickrController(
            MarketEngineService engine,
            CoinGeckoService coinGecko,
            SolanaDevnetService solana,
            PrivyService privy,
            BotMarketMakerService botService
    ) {
        this.engine = engine;
        this.coinGecko = coinGecko;
        this.solana = solana;
        this.privy = privy;
        this.botService = botService;
    }

    @GetMapping("/health")
    public Map<String, Object> health() {
        return Map.of(
                "status", "ok",
                "service", "tickr-backend",
                "persistence", "Spring Data JPA (PostgreSQL / H2 file)",
                "privyConfigured", privy.isConfigured(),
                "privyVaultAddress", privy.getOrCreateVaultAddress(),
                "dbCounts", engine.getDbStats(),
                "coinGeckoConfigured", coinGecko.isApiKeyConfigured(),
                "lastCoinGeckoSync", coinGecko.getLastSuccessfulFetch() != null
                        ? coinGecko.getLastSuccessfulFetch().toString()
                        : "pending",
                "attribution", "Data by CoinGecko API"
        );
    }

    @GetMapping("/icon")
    public ResponseEntity<byte[]> proxyTokenIcon(@RequestParam String url) {
        if (url == null || !(url.startsWith("https://coin-images.coingecko.com/")
                || url.startsWith("https://assets.geckoterminal.com/"))) {
            return ResponseEntity.badRequest().build();
        }
        try {
            CachedIcon cached = iconCache.computeIfAbsent(url, u -> {
                ResponseEntity<byte[]> resp = iconClient.getForEntity(URI.create(u), byte[].class);
                byte[] body = resp.getBody();
                if (body == null || body.length == 0) return new CachedIcon(new byte[0], MediaType.IMAGE_PNG);
                MediaType ct = resp.getHeaders().getContentType();
                if (ct == null) {
                    ct = u.toLowerCase().contains(".png") ? MediaType.IMAGE_PNG : MediaType.IMAGE_JPEG;
                }
                return new CachedIcon(body, ct);
            });
            if (cached.bytes().length == 0) {
                iconCache.remove(url);
                return ResponseEntity.notFound().build();
            }
            return ResponseEntity.ok()
                    .cacheControl(CacheControl.maxAge(1, TimeUnit.DAYS).cachePublic())
                    .contentType(cached.contentType())
                    .body(cached.bytes());
        } catch (Exception ex) {
            return ResponseEntity.notFound().build();
        }
    }

    @GetMapping("/markets")
    public Collection<MarketState> getMarkets() {
        return engine.getCompactMarketsForFeed();
    }

    @GetMapping("/markets/{id}")
    public ResponseEntity<MarketState> getMarket(@PathVariable String id) {
        return engine.getMarket(id)
                .map(ResponseEntity::ok)
                .orElse(ResponseEntity.notFound().build());
    }

    public record AuthRequest(String walletAddress, String handle, String email) {}

    @PostMapping("/auth/devnet")
    public UserSession authDevnet(@RequestBody(required = false) AuthRequest req) {
        return engine.signUpOrConnect(
                req != null ? req.walletAddress() : null,
                req != null ? req.handle() : null,
                req != null ? req.email() : null
        );
    }

    public record AirdropRequest(String walletAddress, Double amountSol) {}

    @PostMapping("/wallet/airdrop")
    public Map<String, Object> airdrop(@RequestBody AirdropRequest req) {
        double amount = (req.amountSol() == null || req.amountSol() <= 0) ? 2.0 : req.amountSol();
        return engine.airdropDevnetSol(req.walletAddress(), amount);
    }

    @GetMapping("/wallet/vault")
    public Map<String, Object> getVault() {
        return Map.of(
                "vaultAddress", privy.getOrCreateVaultAddress(),
                "privyManaged", privy.isConfigured(),
                "cluster", "devnet",
                "rpcUrl", solana.getRpcUrl()
        );
    }

    @GetMapping("/wallet/balance")
    public Map<String, Object> getWalletBalance(@RequestParam String wallet) {
        return engine.getWalletBalanceInfo(wallet);
    }

    @GetMapping("/users/search")
    public List<Map<String, Object>> searchUsers(
            @RequestParam(required = false, defaultValue = "") String q,
            @RequestParam(required = false, defaultValue = "") String exclude
    ) {
        return engine.searchUserProfiles(q, exclude);
    }

    @GetMapping("/wallet/resolve")
    public Map<String, Object> resolveRecipient(@RequestParam String query) {
        return engine.resolveRecipient(query);
    }

    public record TransferRequest(
            String fromWallet,
            String toRecipient,
            double amountSol,
            String txSignature
    ) {}

    @PostMapping("/wallet/transfer")
    public ResponseEntity<?> transferSol(@RequestBody TransferRequest req) {
        try {
            return ResponseEntity.ok(engine.transferSol(
                    req.fromWallet(),
                    req.toRecipient(),
                    req.amountSol(),
                    req.txSignature()
            ));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(Map.of("ok", false, "error", e.getMessage()));
        }
    }

    public record PlaceBetRequest(
            String walletAddress,
            String marketId,
            Direction direction,
            double stakeSol,
            String copiedFromHandle,
            String txSignature
    ) {}

    @PostMapping("/bets")
    public ResponseEntity<?> placeBet(@RequestBody PlaceBetRequest req) {
        try {
            ActiveBet bet = engine.placeBet(
                    req.walletAddress(),
                    req.marketId(),
                    req.direction(),
                    req.stakeSol(),
                    req.copiedFromHandle(),
                    req.txSignature()
            );
            return ResponseEntity.ok(bet);
        } catch (IllegalArgumentException ex) {
            return ResponseEntity.badRequest().body(Map.of("error", ex.getMessage()));
        }
    }

    @GetMapping("/bets")
    public List<ActiveBet> getActiveBets(@RequestParam(required = false) String wallet) {
        return engine.getActiveBets(wallet);
    }

    @GetMapping("/bets/settled")
    public List<BetEntity> getSettledBets(@RequestParam String wallet) {
        return engine.getSettledBets(wallet);
    }

    public record CloseBetRequest(String walletAddress) {}

    @PostMapping("/bets/{betId}/close")
    public ResponseEntity<?> closeBet(
            @PathVariable String betId,
            @RequestBody CloseBetRequest req
    ) {
        try {
            return ResponseEntity.ok(engine.closeBet(betId, req.walletAddress()));
        } catch (IllegalArgumentException ex) {
            return ResponseEntity.badRequest().body(Map.of("error", ex.getMessage()));
        }
    }

    public record PlaceComboRequest(
            String walletAddress,
            double stakeSol,
            List<MarketEngineService.ComboLegRequest> legs,
            String txSignature
    ) {}

    @PostMapping("/combos")
    public ResponseEntity<?> placeCombo(@RequestBody PlaceComboRequest req) {
        try {
            ComboBet combo = engine.placeComboBet(
                    req.walletAddress(),
                    req.stakeSol(),
                    req.legs(),
                    req.txSignature()
            );
            return ResponseEntity.ok(combo);
        } catch (IllegalArgumentException ex) {
            return ResponseEntity.badRequest().body(Map.of("error", ex.getMessage()));
        }
    }

    @GetMapping("/combos")
    public List<ComboBet> getCombos(@RequestParam(required = false) String wallet) {
        return engine.getComboBets(wallet);
    }

    @GetMapping("/history")
    public List<SettledRound> getHistory() {
        return engine.getHistory();
    }

    @GetMapping("/leaderboard")
    public List<LeaderboardEntry> getLeaderboard() {
        return engine.getLeaderboard();
    }

    @GetMapping("/bots")
    public Map<String, Object> getBots() {
        return botService.getBotsStatus();
    }

    @PostMapping("/bots/fund")
    public Map<String, Object> fundBots() {
        return botService.fundBotsFromFaucet();
    }

    @PostMapping("/bots/sweep")
    public Map<String, Object> sweepBots() {
        return botService.sweepBotsToVaultAndRemove();
    }

    @GetMapping("/vault/stats")
    public Map<String, Object> getVaultStats(@RequestParam(required = false) String wallet) {
        return engine.getVaultStats(wallet);
    }

    public record VaultDepositRequest(String walletAddress, double amountSol, String txSignature) {}

    @PostMapping("/vault/deposit")
    public ResponseEntity<?> depositToVault(@RequestBody VaultDepositRequest req) {
        try {
            return ResponseEntity.ok(
                    engine.depositToHouseVault(req.walletAddress(), req.amountSol(), req.txSignature())
            );
        } catch (IllegalArgumentException ex) {
            return ResponseEntity.badRequest().body(Map.of("error", ex.getMessage()));
        }
    }

    public record VaultWithdrawRequest(String walletAddress, double shareFraction) {}

    @PostMapping("/vault/withdraw")
    public ResponseEntity<?> withdrawFromVault(@RequestBody VaultWithdrawRequest req) {
        try {
            return ResponseEntity.ok(
                    engine.withdrawFromHouseVault(req.walletAddress(), req.shareFraction())
            );
        } catch (IllegalArgumentException ex) {
            return ResponseEntity.badRequest().body(Map.of("error", ex.getMessage()));
        }
    }

    @GetMapping("/wallet/txs")
    public List<OnchainTxEntity> getWalletTxs(@RequestParam String wallet) {
        return engine.getWalletTxs(wallet);
    }

    @GetMapping("/copy")
    public List<CopySubscription> getCopySubs(@RequestParam String wallet) {
        return engine.getCopySubscriptions(wallet);
    }

    public record CopyStartRequest(
            String walletAddress,
            String predictorHandle,
            double budgetSol,
            double stakePerRoundSol
    ) {}

    @PostMapping("/copy/start")
    public CopySubscription startCopying(@RequestBody CopyStartRequest req) {
        return engine.startCopying(
                req.walletAddress(),
                req.predictorHandle(),
                req.budgetSol(),
                req.stakePerRoundSol()
        );
    }

    @DeleteMapping("/copy/{handle}")
    public Map<String, String> stopCopying(
            @PathVariable String handle,
            @RequestParam String wallet
    ) {
        engine.stopCopying(wallet, handle);
        return Map.of("status", "stopped", "predictorHandle", handle);
    }

    @GetMapping("/markets/{id}/comments")
    public List<MarketComment> getComments(@PathVariable String id) {
        return engine.getComments(id);
    }

    public record PostCommentRequest(String walletAddress, String text) {}

    @PostMapping("/markets/{id}/comments")
    public MarketComment postComment(
            @PathVariable String id,
            @RequestBody PostCommentRequest req
    ) {
        return engine.postComment(id, req.walletAddress(), req.text());
    }

    public record LikeCommentRequest(int delta) {}

    @PostMapping("/markets/{id}/comments/{commentId}/like")
    public ResponseEntity<?> likeComment(
            @PathVariable String id,
            @PathVariable String commentId,
            @RequestBody(required = false) LikeCommentRequest req
    ) {
        int delta = req != null ? req.delta() : 1;
        MarketComment updated = engine.likeComment(id, commentId, delta);
        if (updated == null) {
            return ResponseEntity.notFound().build();
        }
        return ResponseEntity.ok(updated);
    }
}
