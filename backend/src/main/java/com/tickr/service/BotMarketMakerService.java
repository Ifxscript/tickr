package com.tickr.service;

import com.tickr.model.TickrModels.*;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

import java.util.*;

/**
 * Legacy Devnet Market-Maker Bots (disabled now that tickr. settles directly against the
 * Fixed-Odds House Liquidity Vault). Keeps a one-shot sweep helper to return any remaining
 * bot Devnet SOL back to the House Vault.
 */
@Service
public class BotMarketMakerService {
    private static final Logger log = LoggerFactory.getLogger(BotMarketMakerService.class);

    private final MarketEngineService engine;
    private final PrivyService privy;
    private final SolanaDevnetService solana;

    public BotMarketMakerService(
            MarketEngineService engine,
            PrivyService privy,
            SolanaDevnetService solana
    ) {
        this.engine = engine;
        this.privy = privy;
        this.solana = solana;
    }

    public Map<String, Object> getBotsStatus() {
        String vaultAddr = privy.getOrCreateVaultAddress();
        double vaultBal = Math.max(0.0, solana.getOnchainBalanceSol(vaultAddr));
        return Map.of(
                "enabled", false,
                "reason", "Fixed-Odds House Vault provides direct liquidity — bots disabled.",
                "vaultAddress", vaultAddr,
                "vaultBalanceSol", Math.round(vaultBal * 10000.0) / 10000.0,
                "bots", List.of()
        );
    }

    public Map<String, Object> fundBotsFromFaucet() {
        return Map.of("status", "disabled", "message", "Bots are disabled under Fixed-Odds House Vault mode.");
    }

    /**
     * Sweeps any remaining Devnet SOL from legacy bot wallets back into the House Vault
     * and deletes the bot rows from tickr_users.
     */
    public Map<String, Object> sweepBotsToVaultAndRemove() {
        String vaultAddr = privy.getOrCreateVaultAddress();
        List<Map<String, Object>> swept = new ArrayList<>();
        double totalSwept = 0.0;

        for (UserSession bot : engine.getAllBotUsers()) {
            String addr = bot.walletAddress();
            String wid = engine.getPrivyWalletId(addr);
            double bal = Math.max(0.0, solana.getOnchainBalanceSol(addr));
            // Leave 0.002 SOL for Solana tx fee/rent safety.
            double sendAmt = Math.floor((bal - 0.002) * 10000.0) / 10000.0;
            if (privy.isConfigured() && wid != null && !wid.isBlank() && sendAmt >= 0.002) {
                PrivyService.PrivyTxResult res = privy.signAndSendDevnetTransfer(wid, addr, vaultAddr, sendAmt);
                if (res.ok() && res.signature() != null) {
                    totalSwept += sendAmt;
                    log.info("Swept {} Devnet SOL from {} back to House Vault ({})", sendAmt, bot.handle(), res.signature());
                    swept.add(Map.of(
                            "handle", bot.handle(),
                            "walletAddress", addr,
                            "sweptSol", sendAmt,
                            "signature", res.signature()
                    ));
                } else {
                    swept.add(Map.of(
                            "handle", bot.handle(),
                            "walletAddress", addr,
                            "sweptSol", 0.0,
                            "error", res.error() != null ? res.error() : "transfer skipped"
                    ));
                }
            }
        }

        engine.deleteBotUsers();
        double finalVaultBal = Math.max(0.0, solana.getOnchainBalanceSol(vaultAddr));
        return Map.of(
                "status", "bots_removed",
                "totalSweptSol", Math.round(totalSwept * 10000.0) / 10000.0,
                "vaultAddress", vaultAddr,
                "vaultBalanceSol", Math.round(finalVaultBal * 10000.0) / 10000.0,
                "swept", swept
        );
    }
}
