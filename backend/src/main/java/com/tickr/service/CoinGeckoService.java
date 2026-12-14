package com.tickr.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.tickr.model.TickrModels.TokenMarketSnapshot;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestTemplate;

import java.time.Instant;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Live CoinGecko Onchain Solana API client:
 *  - Discovers live trending & top-volume Solana memecoins via /trending_pools & /pools
 *  - Batch-refreshes live prices, logos, liquidity, 1h/24h volume & 15m buy/sell swap counts
 */
@Service
public class CoinGeckoService {

    private static final Logger log = LoggerFactory.getLogger(CoinGeckoService.class);

    private static final Set<String> IGNORED_SYMBOLS = Set.of(
            "USDC", "USDT", "USDS", "PYUSD", "FDUSD", "DAI", "USDG", "WSOL", "SOL"
    );

    private final RestTemplate restTemplate = new RestTemplate();
    private final String apiKey;
    private final String baseUrl;
    private final String headerName;

    private final Map<String, TokenMarketSnapshot> snapshotCache = new ConcurrentHashMap<>();
    private final Map<String, Integer> trendingRanks = new ConcurrentHashMap<>();
    private volatile List<TokenMarketSnapshot> discoveredTokens = List.of();
    private volatile Instant lastSuccessfulFetch = null;

    public CoinGeckoService(
            @Value("${tickr.coingecko.api-key:}") String apiKey,
            @Value("${tickr.coingecko.base-url:https://pro-api.coingecko.com/api/v3}") String baseUrl,
            @Value("${tickr.coingecko.header-name:x-cg-pro-api-key}") String headerName
    ) {
        this.apiKey = apiKey == null ? "" : apiKey.trim();
        this.baseUrl = baseUrl.endsWith("/") ? baseUrl.substring(0, baseUrl.length() - 1) : baseUrl;
        this.headerName = headerName;
    }

    public boolean isApiKeyConfigured() {
        return !apiKey.isBlank() && !apiKey.equals("your_coingecko_analyst_api_key_here");
    }

    public Instant getLastSuccessfulFetch() {
        return lastSuccessfulFetch;
    }

    public Optional<TokenMarketSnapshot> getCachedSnapshot(String tokenAddress) {
        return Optional.ofNullable(snapshotCache.get(tokenAddress));
    }

    public List<TokenMarketSnapshot> getDiscoveredTokens() {
        return discoveredTokens;
    }

    public boolean isTokenTrending(String tokenAddress) {
        return trendingRanks.containsKey(tokenAddress);
    }

    /**
     * Lightweight 2.5-second live price poll for Solana onchain pools (un-cached DEX swap quotes
     * with CoinGecko Onchain API fallback) so 1m charts move smoothly on real Solana trades.
     */
    public Map<String, Double> refreshFastOnchainPrices(List<String> tokenAddresses) {
        if (tokenAddresses == null || tokenAddresses.isEmpty()) {
            return Map.of();
        }
        Map<String, Double> updated = new HashMap<>();
        List<String> batch = tokenAddresses.stream()
                .filter(a -> a != null && !a.isBlank() && !a.startsWith("cg:"))
                .distinct()
                .limit(30)
                .toList();
        if (batch.isEmpty()) return Map.of();

        // 1. Live un-cached Solana DEX swap quotes (sub-3s updates on Raydium/Orca/Meteora)
        try {
            String dexUrl = "https://api.dexscreener.com/tokens/v1/solana/" + String.join(",", batch);
            JsonNode arr = restTemplate.getForObject(dexUrl, JsonNode.class);
            if (arr != null && arr.isArray()) {
                Map<String, Double> bestLiq = new HashMap<>();
                for (JsonNode pair : arr) {
                    String addr = pair.path("baseToken").path("address").asText("");
                    double p = parseDouble(pair.path("priceUsd"));
                    double liq = parseDouble(pair.path("liquidity").path("usd"));
                    if (addr.isBlank() || p <= 0) continue;
                    if (liq >= bestLiq.getOrDefault(addr, -1.0)) {
                        bestLiq.put(addr, liq);
                        updated.put(addr, p);
                    }
                }
            }
        } catch (Exception ex) {
            log.debug("Live DEX quote poll skipped: {}", ex.getMessage());
        }

        // 2. Fallback to CoinGecko Onchain Simple Token Price API if any token was missed
        if (updated.isEmpty() && isApiKeyConfigured()) {
            try {
                String url = baseUrl + "/onchain/simple/networks/solana/token_price/" + String.join(",", batch);
                JsonNode root = getJson(url);
                JsonNode prices = root != null ? root.path("data").path("attributes").path("token_prices") : null;
                if (prices != null && prices.isObject()) {
                    Iterator<Map.Entry<String, JsonNode>> fields = prices.fields();
                    while (fields.hasNext()) {
                        Map.Entry<String, JsonNode> entry = fields.next();
                        double p = parseDouble(entry.getValue());
                        if (p > 0) updated.put(entry.getKey(), p);
                    }
                }
            } catch (Exception ex) {
                log.debug("Fast CoinGecko onchain price poll skipped: {}", ex.getMessage());
            }
        }

        if (!updated.isEmpty()) {
            lastSuccessfulFetch = Instant.now();
        }
        return updated;
    }

    /**
     * Fetches CoinGecko's curated, verified Top 100 Solana memecoins list
     * via GET /coins/markets?vs_currency=usd&category=solana-meme-coins&per_page=100.
     */
    public List<TokenMarketSnapshot> fetchVerifiedSolanaMemes() {
        if (!isApiKeyConfigured()) {
            return List.of();
        }
        List<TokenMarketSnapshot> verified = new ArrayList<>();
        try {
            String url = baseUrl
                    + "/coins/markets?vs_currency=usd&category=solana-meme-coins"
                    + "&order=market_cap_desc&per_page=100&page=1";
            JsonNode arr = getJson(url);
            if (arr != null && arr.isArray()) {
                int rank = 0;
                for (JsonNode coin : arr) {
                    String cgId = coin.path("id").asText("");
                    String symbol = coin.path("symbol").asText("").toUpperCase().replaceAll("[^A-Z0-9]", "");
                    String name = coin.path("name").asText(symbol);
                    String image = coin.path("image").asText("");
                    double price = parseDouble(coin.path("current_price"));
                    double vol24h = parseDouble(coin.path("total_volume"));
                    double marketCap = parseDouble(coin.path("market_cap"));
                    double change24h = parseDouble(coin.path("price_change_percentage_24h"));
                    double circulating = parseDouble(coin.path("circulating_supply"));
                    double totalSup = parseDouble(coin.path("total_supply"));
                    if (totalSup <= 0) totalSup = parseDouble(coin.path("max_supply"));
                    if (totalSup <= 0) totalSup = circulating;
                    if (circulating <= 0 && totalSup > 0) circulating = totalSup;
                    double locked = Math.max(0.0, totalSup - circulating);
                    String atlDate = coin.path("atl_date").asText("");
                    String launchedAt = formatLaunchDate(atlDate);
                    String launchPlatform = inferLaunchPlatform(cgId, "", "Raydium");

                    if (symbol.isBlank() || symbol.length() > 12 || IGNORED_SYMBOLS.contains(symbol) || price <= 0) {
                        continue;
                    }
                    rank++;
                    double estLiq = Math.max(250_000.0, Math.min(marketCap * 0.06, 45_000_000.0));
                    if (rank <= 20) {
                        estLiq = Math.max(estLiq, 2_000_000.0);
                    }
                    double vol1h = Math.max(vol24h / 24.0, 25_000.0);
                    String addrKey = "cg:" + cgId;
                    TokenMarketSnapshot snap = new TokenMarketSnapshot(
                            addrKey, symbol, name, image, price, estLiq, vol24h, vol1h,
                            change24h, 0, 0, "Raydium", rank,
                            marketCap, totalSup, circulating, locked, launchedAt, launchPlatform
                    );
                    snapshotCache.put(addrKey, snap);
                    verified.add(snap);
                }
                if (!verified.isEmpty()) {
                    lastSuccessfulFetch = Instant.now();
                    log.info("CoinGecko loaded {} verified Solana memecoins (ranks #1–#{}).", verified.size(), verified.size());
                }
            }
        } catch (Exception ex) {
            log.warn("CoinGecko verified Solana memes fetch warning: {}", ex.getMessage());
        }
        return verified;
    }

    /**
     * Discovers live trending & high-volume Solana pools directly from CoinGecko Onchain API.
     */
    public List<TokenMarketSnapshot> discoverLiveSolanaTokens() {
        if (!isApiKeyConfigured()) {
            return List.of();
        }

        Map<String, TokenMarketSnapshot> byAddress = new LinkedHashMap<>();
        try {
            // 1. Live Trending Solana Pools (ideal for Long Tail, Battles, Up/Down, Flow)
            JsonNode trending = getJson(
                    baseUrl + "/onchain/networks/solana/trending_pools?include=base_token,dex&page=1"
            );
            trendingRanks.clear();
            extractPoolsIntoMap(trending, byAddress, true);

            // 2. Top High-Volume Solana Pools (broadens catalog with deep-liquidity tokens)
            JsonNode topPools = getJson(
                    baseUrl + "/onchain/networks/solana/pools?include=base_token,dex&page=1"
            );
            extractPoolsIntoMap(topPools, byAddress, false);

            if (!byAddress.isEmpty()) {
                snapshotCache.putAll(byAddress);
                discoveredTokens = List.copyOf(byAddress.values());
                lastSuccessfulFetch = Instant.now();
                log.info("CoinGecko discovered {} live Solana tokens across trending & top pools.", byAddress.size());
            }
        } catch (Exception ex) {
            log.warn("CoinGecko pool discovery warning: {}", ex.getMessage());
        }
        return discoveredTokens;
    }

    private void extractPoolsIntoMap(
            JsonNode root,
            Map<String, TokenMarketSnapshot> target,
            boolean isTrendingList
    ) {
        if (root == null || !root.has("data") || !root.get("data").isArray()) return;

        Map<String, JsonNode> includedTokens = new HashMap<>();
        if (root.has("included") && root.get("included").isArray()) {
            for (JsonNode inc : root.get("included")) {
                if ("token".equals(inc.path("type").asText())) {
                    includedTokens.put(inc.path("id").asText(), inc);
                }
            }
        }

        int rankCounter = 0;
        for (JsonNode pool : root.get("data")) {
            rankCounter++;
            JsonNode pAttrs = pool.path("attributes");
            String baseTokenId = pool.path("relationships").path("base_token").path("data").path("id").asText("");
            if (!baseTokenId.startsWith("solana_")) continue;
            String address = baseTokenId.substring("solana_".length());

            JsonNode tokenNode = includedTokens.get(baseTokenId);
            String rawSymbol = tokenNode != null
                    ? tokenNode.path("attributes").path("symbol").asText("")
                    : "";
            String rawName = tokenNode != null
                    ? tokenNode.path("attributes").path("name").asText("")
                    : "";
            String imageUrl = tokenNode != null
                    ? tokenNode.path("attributes").path("image_url").asText("")
                    : "";

            // Fallback symbol extraction from pool name ("WIF / SOL")
            if (rawSymbol.isBlank()) {
                String poolName = pAttrs.path("name").asText("");
                if (poolName.contains("/")) {
                    rawSymbol = poolName.split("/")[0].trim();
                }
            }
            String symbol = rawSymbol.toUpperCase().replaceAll("[^A-Z0-9]", "");
            if (symbol.isBlank() || symbol.length() > 12 || IGNORED_SYMBOLS.contains(symbol)) {
                continue;
            }
            if (rawName.isBlank()) rawName = symbol;

            double price = parseDouble(pAttrs.path("base_token_price_usd"));
            double liq = parseDouble(pAttrs.path("reserve_in_usd"));
            double vol24h = parseDouble(pAttrs.path("volume_usd").path("h24"));
            double vol1h = parseDouble(pAttrs.path("volume_usd").path("h1"));
            if (vol1h <= 0 && vol24h > 0) vol1h = vol24h / 24.0;
            double change24h = parseDouble(pAttrs.path("price_change_percentage").path("h24"));
            int buys15m = pAttrs.path("transactions").path("m15").path("buys").asInt(0);
            int sells15m = pAttrs.path("transactions").path("m15").path("sells").asInt(0);
            String dexId = pool.path("relationships").path("dex").path("data").path("id").asText("raydium");
            String dex = capitalizeDex(dexId);
            double fdv = parseDouble(pAttrs.path("fdv_usd"));
            double mcap = parseDouble(pAttrs.path("market_cap_usd"));
            if (mcap <= 0) mcap = fdv;
            double totalSup = (price > 0 && fdv > 0) ? (fdv / price) : 1_000_000_000.0;
            double circulating = (price > 0 && mcap > 0) ? Math.min(totalSup, mcap / price) : totalSup;
            double locked = Math.max(0.0, totalSup - circulating);
            String poolCreated = pAttrs.path("pool_created_at").asText("");
            String launchedAt = formatLaunchDate(poolCreated);
            String launchPlatform = inferLaunchPlatform("", address, dex);

            if (price <= 0 || liq < 25_000) continue;

            int rank = isTrendingList ? rankCounter : trendingRanks.getOrDefault(address, 0);
            if (isTrendingList) {
                trendingRanks.putIfAbsent(address, rankCounter);
            }

            if (!target.containsKey(address)) {
                target.put(address, new TokenMarketSnapshot(
                        address, symbol, rawName, imageUrl, price, liq, vol24h, vol1h,
                        change24h, buys15m, sells15m, dex, rank,
                        mcap, totalSup, circulating, locked, launchedAt, launchPlatform
                ));
            }
        }
    }

    /**
     * Batch-refreshes live Solana token prices & top-pool metrics for any additional tracked addresses.
     */
    public boolean refreshSolanaTokens(Collection<String> tokenAddresses) {
        if (!isApiKeyConfigured() || tokenAddresses.isEmpty()) {
            return false;
        }

        boolean anyUpdated = false;
        try {
            List<String> unique = new ArrayList<>(new LinkedHashSet<>(tokenAddresses));
            // CoinGecko /tokens/multi accepts up to 30 addresses per call.
            for (int start = 0; start < unique.size(); start += 30) {
                List<String> batch = unique.subList(start, Math.min(start + 30, unique.size()));
                String joined = String.join(",", batch);
                String multiUrl = baseUrl + "/onchain/networks/solana/tokens/multi/" + joined + "?include=top_pools";
                JsonNode root = getJson(multiUrl);
                if (root == null || !root.has("data") || !root.get("data").isArray()) continue;

                Map<String, JsonNode> includedPools = new HashMap<>();
                if (root.has("included") && root.get("included").isArray()) {
                    for (JsonNode inc : root.get("included")) {
                        if ("pool".equals(inc.path("type").asText())) {
                            includedPools.put(inc.path("id").asText(), inc);
                        }
                    }
                }

                for (JsonNode tokenNode : root.get("data")) {
                    JsonNode attrs = tokenNode.path("attributes");
                    String address = attrs.path("address").asText("");
                    if (address.isEmpty()) continue;

                    String symbol = attrs.path("symbol").asText("").toUpperCase();
                    String name = attrs.path("name").asText(symbol);
                    double price = parseDouble(attrs.path("price_usd"));
                    String imageUrl = attrs.path("image_url").asText("");
                    double vol24h = parseDouble(attrs.path("volume_usd").path("h24"));
                    double liq = parseDouble(attrs.path("total_reserve_in_usd"));
                    double vol1h = vol24h / 24.0;
                    double change24h = 0.0;
                    int buys15m = 0;
                    int sells15m = 0;
                    String dex = "Raydium";

                    double fdv = parseDouble(attrs.path("fdv_usd"));
                    double mcap = parseDouble(attrs.path("market_cap_usd"));
                    if (mcap <= 0) mcap = fdv;
                    double totalSup = parseDouble(attrs.path("normalized_total_supply"));
                    if (totalSup <= 0 && price > 0 && fdv > 0) totalSup = fdv / price;
                    double circulating = (price > 0 && mcap > 0) ? Math.min(totalSup, mcap / price) : totalSup;
                    double locked = Math.max(0.0, totalSup - circulating);
                    String launchedAt = "";

                    JsonNode relPools = tokenNode.path("relationships").path("top_pools").path("data");
                    if (relPools.isArray() && !relPools.isEmpty()) {
                        String poolId = relPools.get(0).path("id").asText("");
                        JsonNode poolNode = includedPools.get(poolId);
                        if (poolNode != null) {
                            JsonNode pAttrs = poolNode.path("attributes");
                            double poolLiq = parseDouble(pAttrs.path("reserve_in_usd"));
                            if (poolLiq > 0) liq = poolLiq;
                            double pVol1h = parseDouble(pAttrs.path("volume_usd").path("h1"));
                            if (pVol1h > 0) vol1h = pVol1h;
                            change24h = parseDouble(pAttrs.path("price_change_percentage").path("h24"));
                            buys15m = pAttrs.path("transactions").path("m15").path("buys").asInt(0);
                            sells15m = pAttrs.path("transactions").path("m15").path("sells").asInt(0);
                            launchedAt = formatLaunchDate(pAttrs.path("pool_created_at").asText(""));
                            String dexId = poolNode.path("relationships").path("dex").path("data").path("id").asText("");
                            if (!dexId.isEmpty()) {
                                dex = capitalizeDex(dexId);
                            }
                        }
                    }

                    if (price > 0) {
                        TokenMarketSnapshot prev = snapshotCache.get(address);
                        if (imageUrl.isBlank() && prev != null) imageUrl = prev.imageUrl();
                        if (symbol.isBlank() && prev != null) symbol = prev.symbol();
                        if (name.isBlank() && prev != null) name = prev.name();
                        if (launchedAt.isBlank() && prev != null) launchedAt = prev.launchedAt();
                        if (totalSup <= 0 && prev != null) totalSup = prev.totalSupply();
                        if (circulating <= 0 && prev != null) circulating = prev.circulatingSupply();
                        if (locked <= 0 && prev != null) locked = prev.lockedSupply();
                        if (mcap <= 0 && prev != null) mcap = prev.marketCapUsd();
                        String launchPlatform = inferLaunchPlatform("", address, dex);
                        int rank = trendingRanks.getOrDefault(address, prev != null ? prev.trendingRank() : 0);
                        snapshotCache.put(address, new TokenMarketSnapshot(
                                address, symbol, name, imageUrl, price, liq, vol24h, vol1h,
                                change24h, buys15m, sells15m, dex, rank,
                                mcap, totalSup, circulating, locked,
                                launchedAt.isBlank() ? "Solana Mainnet" : launchedAt,
                                launchPlatform
                        ));
                        anyUpdated = true;
                    }
                }
            }

            if (anyUpdated) {
                lastSuccessfulFetch = Instant.now();
            }
        } catch (Exception ex) {
            log.warn("CoinGecko multi-token refresh warning: {}", ex.getMessage());
        }
        return anyUpdated;
    }

    private JsonNode getJson(String url) {
        HttpHeaders headers = new HttpHeaders();
        headers.set(headerName, apiKey);
        headers.set("Accept", "application/json");
        ResponseEntity<JsonNode> resp = restTemplate.exchange(
                url, HttpMethod.GET, new HttpEntity<>(headers), JsonNode.class
        );
        return resp.getBody();
    }

    private double parseDouble(JsonNode node) {
        if (node == null || node.isMissingNode() || node.isNull()) return 0.0;
        if (node.isNumber()) return node.asDouble();
        try {
            return Double.parseDouble(node.asText("0"));
        } catch (NumberFormatException e) {
            return 0.0;
        }
    }

    private String capitalizeDex(String dexId) {
        if (dexId == null || dexId.isBlank()) return "Raydium";
        if (dexId.contains("raydium")) return "Raydium";
        if (dexId.contains("orca")) return "Orca";
        if (dexId.contains("meteora")) return "Meteora";
        if (dexId.contains("pump")) return "PumpSwap";
        return Character.toUpperCase(dexId.charAt(0)) + dexId.substring(1);
    }

    private String inferLaunchPlatform(String cgId, String address, String dex) {
        if (address != null && address.toLowerCase().endsWith("pump")) return "Pump.fun";
        if (cgId != null && (cgId.contains("fartcoin") || cgId.contains("peanut") || cgId.contains("pnut") || cgId.contains("goat"))) {
            return "Pump.fun";
        }
        if (dex != null && dex.toLowerCase().contains("pump")) return "Pump.fun";
        if (dex != null && dex.toLowerCase().contains("meteora")) return "Meteora";
        if (dex != null && dex.toLowerCase().contains("orca")) return "Orca";
        return "Raydium (Solana)";
    }

    private String formatLaunchDate(String iso) {
        if (iso == null || iso.length() < 10) return "";
        // Format YYYY-MM-DD cleanly (e.g. "2024-11-04" -> "Nov 4, 2024")
        try {
            String[] parts = iso.substring(0, 10).split("-");
            int year = Integer.parseInt(parts[0]);
            int month = Integer.parseInt(parts[1]);
            int day = Integer.parseInt(parts[2]);
            String[] months = {"Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"};
            if (month >= 1 && month <= 12) {
                return months[month - 1] + " " + day + ", " + year;
            }
        } catch (Exception ignored) {}
        return iso.substring(0, 10);
    }
}
