# NFT Staking System

A comprehensive, production-ready NFT staking system built with Foundry and OpenZeppelin v5. This system allows NFT holders to stake their tokens and earn ERC20 rewards over time with bonus multipliers for long-term staking.

## 🌟 Features

- **Multi-NFT Staking**: Stake single or multiple NFTs in one transaction
- **Flexible Reward System**: Configurable base reward rates with time-based bonuses
- **Long-term Incentives**: Bonus multipliers for extended staking periods
- **Emergency Controls**: Admin controls for pausing and emergency withdrawals
- **Gas Optimized**: Efficient storage patterns and batch operations
- **Security First**: ReentrancyGuard, access controls, and comprehensive testing
- **Production Ready**: Full test coverage, deployment scripts, and documentation

## 📋 System Overview

### Core Contracts

1. **NFTStaking.sol** - Main staking contract with reward distribution logic
2. **RewardToken.sol** - ERC20 token with capped supply and minter controls  
3. **MockNFT.sol** - Test NFT contract (remove in production)

### Key Features

- **Base Rewards**: Configurable rate per second per staked NFT
- **Bonus Rewards**: Up to 50% bonus for long-term staking (1 year default)
- **Minimum Staking Period**: Prevents MEV and ensures commitment
- **Flexible Administration**: Owner can update rates, periods, and pause system
- **Emergency Withdrawal**: Safety mechanism for unforeseen circumstances

## 🛠 Installation & Setup

### Prerequisites

- [Foundry](https://getfoundry.sh/) installed
- [Git](https://git-scm.com/) installed  
- [Node.js](https://nodejs.org/) (optional, for frontend integration)

### Quick Start

```bash
# Clone the repository
git clone <your-repo-url>
cd nft-staking-system

# Install dependencies
make install

# Copy environment template
cp .env.example .env

# Edit .env with your configuration
# Add your RPC URLs, private keys, and API keys

# Build contracts
make build

# Run tests
make test

# Deploy to Sepolia testnet
make deploy-sepolia
```

### Environment Setup

Create a `.env` file with the following variables:

```bash
# RPC URLs
SEPOLIA_RPC_URL=https://eth-sepolia.g.alchemy.com/v2/YOUR_API_KEY
MAINNET_RPC_URL=https://eth-mainnet.g.alchemy.com/v2/YOUR_API_KEY

# Private Keys (NEVER commit real keys to git)
SEPOLIA_PRIVATE_KEY=0x...
MAINNET_PRIVATE_KEY=0x...

# Etherscan API Key for verification
ETHERSCAN_API_KEY=YOUR_ETHERSCAN_API_KEY

# Deployer address
DEPLOYER_ADDRESS=0x...
```

## 🧪 Testing

### Run All Tests
```bash
make test
```

### Test Categories
```bash
# Unit tests only
make test-unit

# Integration tests only  
make test-integration

# Gas usage report
make test-gas

# Coverage report
make test-coverage
```

### Test Coverage

The system includes comprehensive tests covering:
- Unit tests for all contract functions
- Integration tests for complete user flows
- Edge cases and error conditions
- Gas optimization validation
- Security vulnerability checks

## 🚀 Deployment

### Local Development
```bash
# Start local Anvil node
make anvil

# Deploy to local network
make deploy-local
```

### Testnet Deployment
```bash
# Deploy to Sepolia
make deploy-sepolia
```

### Mainnet Deployment
```bash
# Deploy to Mainnet (use with caution)
make deploy-mainnet
```

## 📖 Usage Examples

### Staking NFTs

```solidity
// Approve staking contract to transfer your NFTs
mockNFT.setApprovalForAll(stakingContractAddress, true);

// Stake a single NFT
nftStaking.stakeNFT(tokenId);

// Stake multiple NFTs
uint256[] memory tokenIds = [1, 2, 3];
nftStaking.stakeNFTs(tokenIds);
```

### Claiming Rewards

```solidity
// Claim rewards without unstaking
nftStaking.claimRewards();

// Check pending rewards
uint256 pending = nftStaking.getPendingRewards(tokenId);
uint256 totalPending = nftStaking.getTotalPendingRewards(userAddress);
```

### Unstaking NFTs

```solidity
// Unstake single NFT (automatically claims rewards)
nftStaking.unstakeNFT(tokenId);

// Unstake multiple NFTs
uint256[] memory tokenIds = [1, 2, 3];
nftStaking.unstakeNFTs(tokenIds);
```

## 🔧 Contract Interactions

### Using Cast (Command Line)

```bash
# Check pending rewards
cast call $NFT_STAKING_ADDRESS "getPendingRewards(uint256)" $TOKEN_ID --rpc-url $SEPOLIA_RPC_URL

# Stake an NFT
cast send $NFT_STAKING_ADDRESS "stakeNFT(uint256)" $TOKEN_ID --rpc-url $SEPOLIA_RPC_URL --private-key $SEPOLIA_PRIVATE_KEY

# Claim rewards
cast send $NFT_STAKING_ADDRESS "claimRewards()" --rpc-url $SEPOLIA_RPC_URL --private-key $SEPOLIA_PRIVATE_KEY
```

### Frontend Integration (TypeScript/ethers.js example)

```typescript
import { ethers } from 'ethers';
import NFTStakingABI from './abis/NFTStaking.json';

const provider = new ethers.JsonRpcProvider(process.env.RPC_URL);
const signer = new ethers.Wallet(process.env.PRIVATE_KEY, provider);
const stakingContract = new ethers.Contract(contractAddress, NFTStakingABI, signer);

// Stake NFT
async function stakeNFT(tokenId: number) {
  const tx = await stakingContract.stakeNFT(tokenId);
  await tx.wait();
}

// Get pending rewards
async function getPendingRewards(tokenId: number) {
  return await stakingContract.getPendingRewards(tokenId);
}

// Claim rewards
async function claimRewards() {
  const tx = await stakingContract.claimRewards();
  await tx.wait();
}
```

## ⚡ Gas Optimization Features

- **Packed Structs**: Efficient storage layout
- **Batch Operations**: Stake/unstake multiple NFTs in one transaction
- **Minimal Storage**: Only essential data stored on-chain
- **Efficient Loops**: Gas-optimized iteration patterns
- **Event Indexing**: Proper event indexing for efficient querying

## 🔒 Security Features

- **ReentrancyGuard**: Protection against reentrancy attacks
- **Access Controls**: Owner-only administrative functions
- **Pause Mechanism**: Emergency pause capability
- **Input Validation**: Comprehensive parameter validation
- **Safe Math**: Built-in overflow protection (Solidity 0.8+)
- **Emergency Withdrawal**: Last resort recovery mechanism

## 📊 Contract Parameters

### Default Configuration

- **Base Reward Rate**: 0.001 tokens per second per NFT
- **Minimum Staking Period**: 1 day (24 hours)
- **Maximum Bonus Period**: 365 days (1 year)
- **Bonus Multiplier**: 50% (5000 basis points)
- **Reward Token Cap**: 100,000,000 tokens

### Configurable by Owner

- Reward rates and bonus multipliers
- Staking periods and timeframes
- Emergency controls and pause state
- Minter permissions for reward token

## 🔄 Upgrade Patterns

While the current contracts are not upgradeable (for security), you can:

1. Deploy new versions with migration functions
2. Use proxy patterns in future versions
3. Implement governance for parameter updates
4. Create migration incentives for users

## 🐛 Troubleshooting

### Common Issues

1. **"Insufficient allowance"**: Approve the staking contract to transfer your NFTs
2. **"Minimum staking period not met"**: Wait for the minimum period before unstaking
3. **"Not token owner"**: Only the original staker can unstake their NFTs
4. **"Contract paused"**: Admin has paused the contract, wait for unpausing

### Debug Commands

```bash
# Check contract state
cast call $NFT_STAKING_ADDRESS "totalStaked()" --rpc-url $SEPOLIA_RPC_URL
cast call $NFT_STAKING_ADDRESS "paused()" --rpc-url $SEPOLIA_RPC_URL

# Check user approvals
cast call $NFT_ADDRESS "isApprovedForAll(address,address)" $USER_ADDRESS $STAKING_ADDRESS --rpc-url $SEPOLIA_RPC_URL
```

## 📈 Monitoring & Analytics

### Key Metrics to Track

- Total NFTs staked
- Total rewards distributed
- Average staking duration
- User participation rates
- Gas costs per operation

### Event Monitoring

The contracts emit comprehensive events for:
- Staking/unstaking activities
- Reward claims
- Administrative changes
- Emergency actions

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Write comprehensive tests
4. Follow the coding standards
5. Submit a pull request

### Coding Standards

- Use named imports
- Include comprehensive documentation
- Follow Solidity style guide
- Write unit tests for all functions
- Use descriptive variable names

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## ⚠️ Disclaimer

This code is provided as-is for educational and development purposes. Always conduct thorough testing and security audits before deploying to mainnet. The authors are not responsible for any losses or damages.

## 🆘 Support

For questions and support:
- Create an issue in the GitHub repository
- Join our Discord community
- Check the documentation wiki

---

Built with ❤️ using Kundan(CodeBlocker736)