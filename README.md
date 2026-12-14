# tickr.

A Solana memecoin prediction platform built around fixed-odds markets.

* **Live App:** https://tickr-flax-iota.vercel.app
* **Live API:** https://tickr-production-4488d0d0.up.railway.app

`tickr.` lets users predict price movements and other market activity across Solana memecoins. Users can place individual bets or combine multiple predictions into a single ticket.

The project runs on Solana Devnet and uses CoinGecko API for market data.

## Features

* **Singles:** Place bets on individual markets, including Up/Down, token battles, volume and DEX activity.
* **Combos:** Combine 2–6 predictions into one ticket with combined odds of up to 50x.
* **House Vault:** A shared liquidity vault where users can deposit Devnet SOL and receive `tLP` shares.
* **Leaderboard:** Track top predictors and copy their positions.
* **Live Markets:** Browse Solana memecoins and their market data.

## Tech Stack

### Frontend
* Flutter Web
* Dart

### Backend
* Java 21
* Spring Boot 3
* Spring Data JPA

### Database
* H2 (local development)
* PostgreSQL (production)

### Integrations
* CoinGecko API
* Privy Authentication
* Solana Devnet
* Phantom / Solflare

## Getting Started

### Requirements
* Java 21
* Maven
* Flutter SDK
* Solana wallet
* CoinGecko API key
* Privy App ID and App Secret

### 1. Clone the repository

```bash
git clone https://github.com/Ifxscript/tickr.git
cd tickr
```

### 2. Configure environment variables

Copy the example environment file:

```bash
cp .env.example .env
```

Add your CoinGecko and Privy credentials.

### 3. Start the backend

```bash
cd backend
mvn spring-boot:run
```

Backend runs at `http://127.0.0.1:8081`.

### 4. Start the frontend

Open another terminal:

```bash
cd frontend
flutter pub get
flutter run -d web-server --web-port=8080 --web-hostname=127.0.0.1
```

Frontend runs at `http://127.0.0.1:8080`.

## Deployment

* **Backend:** Render
* **Database:** PostgreSQL
* **Frontend:** Vercel or Netlify

See `.env.example` for the required environment variables.

## Network

`tickr.` currently runs on Solana Devnet. All SOL transactions use test SOL and have no real monetary value.

## Data

Data by CoinGecko API — market data is provided by CoinGecko, including its Solana Onchain API.
