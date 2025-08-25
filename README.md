# Ajo Chain - Blockchain-Based Tontine

A decentralized African-style savings group (Tontine/Ajo) built on the Stacks blockchain using Clarity smart contracts.

## 🌍 What is a Tontine/Ajo?

A Tontine is a traditional African savings system where a group of people contribute a fixed amount regularly (weekly/monthly). The total pool is given to one member each round until everyone has received their payout once.

## 🚀 How Ajo Chain Works

1. **Join a Group**: Participants join a savings circle by contributing an initial deposit
2. **Weekly Contributions**: Each member contributes a fixed amount weekly
3. **Random Selection**: Smart contract randomly selects the payout recipient each round
4. **Transparent Payouts**: Selected member receives the entire weekly pool
5. **Complete Cycle**: Process continues until every participant has received exactly one payout

## 💡 Key Features

- **Trustless**: No need for a traditional group leader - smart contract handles everything
- **Transparent**: All transactions and selections are recorded on-chain
- **Fair**: Cryptographically secure random selection ensures fairness
- **Automated**: No manual intervention required for payouts
- **Global**: Participate from anywhere in the world

## 🛠 Technology Stack

- **Blockchain**: Stacks
- **Smart Contract**: Clarity
- **Testing**: Vitest with Clarinet SDK
- **Development**: Clarinet

## 🏃‍♀️ Quick Start

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js and npm

### Installation

```bash
git clone https://github.com/johnsonejro/Ajo-chain.git
cd Ajo-chain/Ajo_chain
npm install
```

### Testing

```bash
# Run all tests
npm test

# Run tests with coverage
npm run test:report

# Watch mode for development
npm run test:watch
```

### Deploy

```bash
# Check contract syntax
clarinet check

# Deploy to testnet
clarinet deploy --testnet
```

## 📋 Contract Functions

### Public Functions
- `join-group()` - Join a savings group
- `contribute()` - Make weekly contribution
- `trigger-payout()` - Trigger random payout selection

### Read-Only Functions
- `get-group-info()` - Get group details
- `get-member-status()` - Check member contribution status
- `get-next-payout()` - View next payout amount

## 🔧 Project Structure

```
Ajo_chain/
├── contracts/
│   └── ajochain.clar          # Main smart contract
├── tests/
│   └── ajochain.test.ts       # Contract tests
├── settings/
│   ├── Devnet.toml           # Development settings
│   ├── Testnet.toml          # Testnet configuration
│   └── Mainnet.toml          # Mainnet configuration
└── Clarinet.toml             # Project configuration
```

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## 📄 License

This project is licensed under the ISC License.

## 🌟 Vision

Bringing traditional African financial wisdom to the blockchain, enabling global participation in time-tested savings methodologies with modern security and transparency.

---

**Built with ❤️ for the global African diaspora and financial inclusion advocates worldwide.**