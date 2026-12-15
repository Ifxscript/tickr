package com.tickr.service;

import com.fasterxml.jackson.databind.JsonNode;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.*;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Service;
import org.springframework.web.client.HttpClientErrorException;
import org.springframework.web.client.RestTemplate;

import java.io.ByteArrayOutputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.util.*;

/**
 * Real Privy REST API v1 integration for tickr.:
 *  - Creates & looks up real Privy Users + real Privy Solana Server Wallets
 *  - Signs & broadcasts real Solana Devnet SOL transfers via Privy TEE (`signAndSendTransaction`)
 *  - Uses Solana Devnet CAIP-2 chain ID: solana:EtWTRABZaYq6iMfeYKouRu166VU2xqa1
 */
@Service
public class PrivyService {

    private static final Logger log = LoggerFactory.getLogger(PrivyService.class);
    private static final String SOLANA_DEVNET_CAIP2 = "solana:EtWTRABZaYq6iMfeYKouRu166VU2xqa1";

    private final RestTemplate restTemplate;
    private final SolanaDevnetService solana;
    private final String appId;
    private final String appSecret;
    private final String baseUrl;

    private volatile String vaultPrivyWalletId;
    private volatile String vaultAddress;

    public PrivyService(
            SolanaDevnetService solana,
            @Value("${tickr.privy.app-id:}") String appId,
            @Value("${tickr.privy.app-secret:}") String appSecret,
            @Value("${tickr.privy.base-url:https://api.privy.io/v1}") String baseUrl
    ) {
        SimpleClientHttpRequestFactory rf = new SimpleClientHttpRequestFactory();
        rf.setConnectTimeout(5000);
        rf.setReadTimeout(10000);
        this.restTemplate = new RestTemplate(rf);
        this.solana = solana;
        this.appId = appId == null ? "" : appId.trim();
        this.appSecret = appSecret == null ? "" : appSecret.trim();
        this.baseUrl = baseUrl.endsWith("/") ? baseUrl.substring(0, baseUrl.length() - 1) : baseUrl;
    }

    public boolean isConfigured() {
        return !appId.isBlank() && !appSecret.isBlank() && !appId.equals("your_privy_app_id_here");
    }

    public String getAppId() {
        return appId;
    }

    public record PrivyAccountResult(
            String privyUserId,
            String privyWalletId,
            String solanaAddress,
            boolean createdInPrivy
    ) {}

    public record PrivyTxResult(
            boolean ok,
            String signature,
            String error
    ) {}

    /**
     * Ensures tickr. has a real Privy Server Solana Wallet acting as the Devnet Escrow Vault.
     */
    public synchronized String getOrCreateVaultAddress() {
        if (vaultAddress != null && !vaultAddress.isBlank()) return vaultAddress;
        if (!isConfigured()) return solana.getVaultAddress();

        try {
            // Look up existing Privy Solana wallets and pin our dedicated funded Escrow Vault
            // (never accidentally pick a newly created user/bot wallet, since Privy lists newest-first).
            JsonNode list = exchange(HttpMethod.GET, "/wallets?chain_type=solana&limit=50", null);
            if (list != null && list.has("data") && list.get("data").isArray() && !list.get("data").isEmpty()) {
                JsonNode data = list.get("data");
                JsonNode chosen = null;
                for (JsonNode w : data) {
                    String addr = w.path("address").asText("");
                    if ("81uxmKN3DnHw3LDeq15WaLFVfvDXPPKxSFZ6Joxy4VxF".equals(addr)) {
                        chosen = w;
                        break;
                    }
                }
                if (chosen == null) {
                    // Fallback: pick the oldest wallet in the list (last item) as the stable vault.
                    chosen = data.get(data.size() - 1);
                }
                vaultPrivyWalletId = chosen.path("id").asText("");
                vaultAddress = chosen.path("address").asText("");
                if (!vaultAddress.isBlank()) {
                    log.info("Privy Solana Devnet Vault loaded: {} (walletId={})", vaultAddress, vaultPrivyWalletId);
                    return vaultAddress;
                }
            }

            JsonNode created = exchange(HttpMethod.POST, "/wallets", Map.of("chain_type", "solana"));
            if (created != null && created.has("address")) {
                vaultPrivyWalletId = created.path("id").asText("");
                vaultAddress = created.path("address").asText("");
                log.info("Privy Solana Devnet Vault created: {} (walletId={})", vaultAddress, vaultPrivyWalletId);
                return vaultAddress;
            }
        } catch (Exception ex) {
            log.warn("Privy vault init warning: {}", ex.getMessage());
        }
        return solana.getVaultAddress();
    }

    public String getVaultPrivyWalletId() {
        if (vaultPrivyWalletId == null) getOrCreateVaultAddress();
        return vaultPrivyWalletId;
    }

    /**
     * Provisions a standalone Privy Server Solana Wallet (used for autonomous Devnet Market-Maker Agents).
     */
    public PrivyAccountResult createServerSolanaWallet() {
        if (!isConfigured()) {
            return new PrivyAccountResult(null, null, solana.generateDevnetAddress(), false);
        }
        try {
            JsonNode walletResp = exchange(HttpMethod.POST, "/wallets", Map.of("chain_type", "solana"));
            if (walletResp != null && walletResp.has("address")) {
                String wid = walletResp.path("id").asText("");
                String addr = walletResp.path("address").asText("");
                if (!addr.isBlank()) {
                    log.info("Privy Server Solana Bot Wallet created: {} (walletId={})", addr, wid);
                    return new PrivyAccountResult(null, wid, addr, true);
                }
            }
        } catch (Exception ex) {
            log.warn("Privy bot wallet creation warning: {}", ex.getMessage());
        }
        return new PrivyAccountResult(null, null, solana.generateDevnetAddress(), false);
    }

    /**
     * Convenience wrapper to send real Devnet SOL from the tickr. Escrow Vault to a recipient wallet.
     */
    public PrivyTxResult sendSolFromVault(String toAddress, double amountSol) {
        String vaultWid = getVaultPrivyWalletId();
        String vaultAddr = getOrCreateVaultAddress();
        if (!isConfigured() || vaultWid == null || vaultWid.isBlank() || amountSol < 0.0001) {
            return new PrivyTxResult(false, null, "Vault not configured or amount too small");
        }
        return signAndSendDevnetTransfer(vaultWid, vaultAddr, toAddress, amountSol);
    }

    /**
     * Registers or fetches a real Privy User and provisions a real Privy Solana Wallet for them.
     */
    public PrivyAccountResult authenticateOrCreateUser(String email, String externalWalletAddress) {
        if (!isConfigured()) {
            return new PrivyAccountResult(
                    null, null,
                    (externalWalletAddress != null && externalWalletAddress.length() >= 32)
                            ? externalWalletAddress
                            : solana.generateDevnetAddress(),
                    false
            );
        }

        // Case 1: External Solana wallet (Phantom / Solflare) -> link as real Privy user
        if (externalWalletAddress != null && externalWalletAddress.trim().length() >= 32) {
            String addr = externalWalletAddress.trim();
            try {
                JsonNode existing = tryExchange(
                        HttpMethod.POST,
                        "/users/wallet/address",
                        Map.of("address", addr)
                );
                if (existing != null && existing.has("id")) {
                    return new PrivyAccountResult(existing.path("id").asText(), null, addr, true);
                }
                JsonNode created = exchange(
                        HttpMethod.POST,
                        "/users",
                        Map.of(
                                "linked_accounts", List.of(Map.of(
                                        "type", "wallet",
                                        "address", addr,
                                        "chain_type", "solana"
                                ))
                        )
                );
                if (created != null && created.has("id")) {
                    log.info("Linked external Solana wallet {} to Privy user {}", addr, created.path("id").asText());
                    return new PrivyAccountResult(created.path("id").asText(), null, addr, true);
                }
            } catch (Exception ex) {
                log.warn("Privy wallet user sync warning: {}", ex.getMessage());
            }
            return new PrivyAccountResult(null, null, addr, false);
        }

        // Case 2: Email / Google sign-in -> real Privy User + real Privy Server Solana Wallet
        String cleanEmail = (email != null && email.contains("@"))
                ? email.trim().toLowerCase()
                : ("trader_" + System.currentTimeMillis() + "@tickr.devnet");
        String userId = null;
        try {
            JsonNode existing = tryExchange(
                    HttpMethod.POST,
                    "/users/email/address",
                    Map.of("address", cleanEmail)
            );
            if (existing != null && existing.has("id")) {
                userId = existing.path("id").asText();
            } else {
                JsonNode created = exchange(
                        HttpMethod.POST,
                        "/users",
                        Map.of(
                                "linked_accounts", List.of(Map.of(
                                        "type", "email",
                                        "address", cleanEmail
                                ))
                        )
                );
                if (created != null && created.has("id")) {
                    userId = created.path("id").asText();
                }
            }

            // Provision a real Privy Server Solana Wallet so Privy can sign & send real Devnet txs!
            JsonNode wallet = exchange(HttpMethod.POST, "/wallets", Map.of("chain_type", "solana"));
            if (wallet != null && wallet.has("address")) {
                String walletId = wallet.path("id").asText("");
                String address = wallet.path("address").asText("");
                log.info("Provisioned real Privy Solana Wallet {} (id={}) for user {}", address, walletId, userId);
                return new PrivyAccountResult(userId, walletId, address, true);
            }
        } catch (Exception ex) {
            log.warn("Privy email user creation warning: {}", ex.getMessage());
        }

        return new PrivyAccountResult(userId, null, solana.generateDevnetAddress(), false);
    }

    /**
     * Builds a real Solana Devnet SystemProgram.transfer transaction and asks Privy TEE
     * to sign & broadcast it on Solana Devnet (`solana:EtWTRABZaYq6iMfeYKouRu166VU2xqa1`).
     */
    public PrivyTxResult signAndSendDevnetTransfer(
            String privyWalletId,
            String fromAddress,
            String toAddress,
            double amountSol
    ) {
        if (!isConfigured() || privyWalletId == null || privyWalletId.isBlank()) {
            return new PrivyTxResult(false, null, "Privy wallet not configured for server signing.");
        }
        try {
            String blockhash = solana.getLatestBlockhash();
            if (blockhash.isBlank()) {
                return new PrivyTxResult(false, null, "Could not fetch Solana Devnet blockhash.");
            }
            long lamports = Math.round(amountSol * 1_000_000_000L);
            String base64Tx = buildUnsignedSolanaTransferBase64(fromAddress, toAddress, lamports, blockhash);

            Map<String, Object> body = Map.of(
                    "method", "signAndSendTransaction",
                    "caip2", SOLANA_DEVNET_CAIP2,
                    "params", Map.of(
                            "transaction", base64Tx,
                            "encoding", "base64"
                    )
            );
            JsonNode resp = exchange(HttpMethod.POST, "/wallets/" + privyWalletId + "/rpc", body);
            String hash = resp != null ? resp.path("data").path("hash").asText("") : "";
            if (!hash.isBlank()) {
                log.info("Privy signed & broadcast REAL Solana Devnet tx: {}", hash);
                return new PrivyTxResult(true, hash, null);
            }
            return new PrivyTxResult(false, null, "Privy did not return a transaction hash.");
        } catch (HttpClientErrorException ex) {
            String errBody = ex.getResponseBodyAsString();
            log.info("Privy Devnet tx response ({}): {}", ex.getStatusCode(), errBody);
            return new PrivyTxResult(false, null, "Devnet tx failed (ensure wallet has real Devnet SOL): " + ex.getStatusCode());
        } catch (Exception ex) {
            return new PrivyTxResult(false, null, ex.getMessage());
        }
    }

    /**
     * Serializes a standard legacy Solana transaction containing 1 SystemProgram.transfer instruction.
     */
    private String buildUnsignedSolanaTransferBase64(
            String fromAddress,
            String toAddress,
            long lamports,
            String recentBlockhash
    ) {
        byte[] from32 = solana.decodeBase58To32Bytes(fromAddress);
        byte[] to32 = solana.decodeBase58To32Bytes(toAddress);
        byte[] sysProg32 = new byte[32]; // SystemProgram = 32 zero bytes ("11111111111111111111111111111111")
        byte[] bh32 = solana.decodeBase58To32Bytes(recentBlockhash);

        ByteArrayOutputStream out = new ByteArrayOutputStream();
        // 1. Signatures array: count = 1, 64 zero bytes placeholder
        out.write(1);
        out.writeBytes(new byte[64]);

        // 2. Message header: numRequiredSignatures=1, numReadonlySigned=0, numReadonlyUnsigned=1
        out.write(1);
        out.write(0);
        out.write(1);

        // 3. Account keys: count = 3 (from, to, SystemProgram)
        out.write(3);
        out.writeBytes(from32);
        out.writeBytes(to32);
        out.writeBytes(sysProg32);

        // 4. Recent blockhash (32 bytes)
        out.writeBytes(bh32);

        // 5. Instructions: count = 1
        out.write(1);
        out.write(2); // programIdIndex = 2 (SystemProgram)
        out.write(2); // accounts length = 2
        out.write(0); // from index
        out.write(1); // to index

        // Instruction data: 12 bytes (u32 LE transfer=2 + u64 LE lamports)
        ByteBuffer data = ByteBuffer.allocate(12).order(ByteOrder.LITTLE_ENDIAN);
        data.putInt(2);
        data.putLong(lamports);
        out.write(12);
        out.writeBytes(data.array());

        return Base64.getEncoder().encodeToString(out.toByteArray());
    }

    private JsonNode tryExchange(HttpMethod method, String path, Object payload) {
        try {
            return exchange(method, path, payload);
        } catch (HttpClientErrorException.NotFound nf) {
            return null;
        }
    }

    private JsonNode exchange(HttpMethod method, String path, Object payload) {
        HttpHeaders headers = new HttpHeaders();
        headers.setContentType(MediaType.APPLICATION_JSON);
        headers.set("privy-app-id", appId);
        String basic = Base64.getEncoder().encodeToString((appId + ":" + appSecret).getBytes(StandardCharsets.UTF_8));
        headers.set("Authorization", "Basic " + basic);
        HttpEntity<Object> entity = payload != null ? new HttpEntity<>(payload, headers) : new HttpEntity<>(headers);
        ResponseEntity<JsonNode> resp = restTemplate.exchange(baseUrl + path, method, entity, JsonNode.class);
        return resp.getBody();
    }
}
