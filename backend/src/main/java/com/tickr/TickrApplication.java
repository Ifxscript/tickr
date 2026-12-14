package com.tickr;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.scheduling.annotation.EnableScheduling;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

@SpringBootApplication
@EnableScheduling
public class TickrApplication {

    public static void main(String[] args) {
        loadDotEnvIfPresent();
        SpringApplication.run(TickrApplication.class, args);
    }

    /**
     * Loads key=value pairs from .env (in project root or backend/) into System properties
     * so COINGECKO_API_KEY is picked up automatically without shell exports.
     */
    private static void loadDotEnvIfPresent() {
        List<Path> candidates = List.of(
                Path.of(".env"),
                Path.of("../.env")
        );
        for (Path path : candidates) {
            if (Files.isRegularFile(path)) {
                try {
                    for (String raw : Files.readAllLines(path)) {
                        String line = raw.trim();
                        if (line.isEmpty() || line.startsWith("#")) continue;
                        int eq = line.indexOf('=');
                        if (eq <= 0) continue;
                        String key = line.substring(0, eq).trim();
                        String value = line.substring(eq + 1).trim();
                        if ((value.startsWith("\"") && value.endsWith("\""))
                                || (value.startsWith("'") && value.endsWith("'"))) {
                            value = value.substring(1, value.length() - 1);
                        }
                        if (System.getenv(key) == null && System.getProperty(key) == null && !value.isEmpty()) {
                            System.setProperty(key, value);
                        }
                    }
                    break;
                } catch (IOException ignored) {
                }
            }
        }
    }
}
