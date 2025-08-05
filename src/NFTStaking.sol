// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {RewardToken} from "./RewardToken.sol";

/**
 * @title NFTStaking
 * @dev A comprehensive NFT staking contract that allows users to stake NFTs and earn ERC20 rewards
 * @notice Users can stake their NFTs to earn rewards over time based on configurable rates
 */
contract NFTStaking is IERC721Receiver, ReentrancyGuard, Pausable, Ownable {
    using Math for uint256;

    /// @dev Struct to store staking information for each NFT
    struct StakeInfo {
        address owner;
        uint256 tokenId;
        uint256 timestamp;
        uint256 rewardDebt;
    }

    /// @dev Struct to store user staking statistics
    struct UserInfo {
        uint256[] stakedTokens;
        uint256 totalRewardsClaimed;
        uint256 lastClaimTimestamp;
    }

    /// @notice The NFT contract that can be staked
    IERC721 public immutable nftContract;
    
    /// @notice The reward token contract
    RewardToken public immutable rewardToken;
    
    /// @notice Base reward rate per second per NFT (in wei)
    uint256 public baseRewardRate;
    
    /// @notice Minimum staking duration in seconds
    uint256 public minimumStakingPeriod;
    
    /// @notice Maximum staking duration for bonus calculation
    uint256 public maximumBonusPeriod;
    
    /// @notice Bonus multiplier (basis points, 10000 = 100%)
    uint256 public bonusMultiplier;
    
    /// @notice Total number of NFTs currently staked
    uint256 public totalStaked;
    
    /// @notice Emergency withdrawal enabled flag
    bool public emergencyWithdrawEnabled;

    /// @dev Mapping from token ID to stake information
    mapping(uint256 => StakeInfo) public stakedTokens;
    
    /// @dev Mapping from user address to their staking info
    mapping(address => UserInfo) public userInfo;
    
    /// @dev Mapping to track if a token is currently staked
    mapping(uint256 => bool) public isStaked;

    // Events
    event NFTStaked(address indexed user, uint256 indexed tokenId, uint256 timestamp);
    event NFTUnstaked(address indexed user, uint256 indexed tokenId, uint256 timestamp);
    event RewardsClaimed(address indexed user, uint256 amount);
    event RewardRateUpdated(uint256 oldRate, uint256 newRate);
    event StakingPeriodUpdated(uint256 oldPeriod, uint256 newPeriod);
    event BonusConfigUpdated(uint256 maxPeriod, uint256 multiplier);
    event EmergencyWithdrawToggled(bool enabled);

    // Custom Errors
    error NotTokenOwner();
    error TokenNotStaked();
    error TokenAlreadyStaked();
    error MinimumStakingPeriodNotMet();
    error InvalidRewardRate();
    error InvalidStakingPeriod();
    error InvalidBonusConfig();
    error NoRewardsToClaim();
    error TokenTransferFailed();
    error ZeroAddress();
    error EmergencyWithdrawNotEnabled();

    modifier onlyTokenOwner(uint256 tokenId) {
        if (stakedTokens[tokenId].owner != msg.sender) revert NotTokenOwner();
        _;
    }

    modifier tokenMustBeStaked(uint256 tokenId) {
        if (!isStaked[tokenId]) revert TokenNotStaked();
        _;
    }

    modifier notZeroAddress(address addr) {
        if (addr == address(0)) revert ZeroAddress();
        _;
    }

    constructor(
        address _nftContract,
        address _rewardToken,
        uint256 _baseRewardRate,
        uint256 _minimumStakingPeriod,
        address _owner
    ) 
        Ownable(_owner)
        notZeroAddress(_nftContract)
        notZeroAddress(_rewardToken)
        notZeroAddress(_owner)
    {
        if (_baseRewardRate == 0) revert InvalidRewardRate();
        if (_minimumStakingPeriod == 0) revert InvalidStakingPeriod();

        nftContract = IERC721(_nftContract);
        rewardToken = RewardToken(_rewardToken);
        baseRewardRate = _baseRewardRate;
        minimumStakingPeriod = _minimumStakingPeriod;
        maximumBonusPeriod = 365 days; // Default 1 year
        bonusMultiplier = 5000; // Default 50% bonus
    }

    /**
     * @notice Stake multiple NFTs at once
     * @param tokenIds Array of token IDs to stake
     */
    function stakeNFTs(uint256[] calldata tokenIds) external nonReentrant whenNotPaused {
        uint256 length = tokenIds.length;
        if (length == 0) return;

        for (uint256 i = 0; i < length; ++i) {
            _stakeNFT(tokenIds[i]);
        }
    }

    /**
     * @notice Stake a single NFT
     * @param tokenId Token ID to stake
     */
    function stakeNFT(uint256 tokenId) external nonReentrant whenNotPaused {
        _stakeNFT(tokenId);
    }

    /**
     * @notice Unstake multiple NFTs and claim rewards
     * @param tokenIds Array of token IDs to unstake
     */
    function unstakeNFTs(uint256[] calldata tokenIds) external nonReentrant {
        uint256 length = tokenIds.length;
        if (length == 0) return;

        uint256 totalRewards = 0;
        
        for (uint256 i = 0; i < length; ++i) {
            totalRewards += _unstakeNFT(tokenIds[i]);
        }

        if (totalRewards > 0) {
            rewardToken.mint(msg.sender, totalRewards);
            userInfo[msg.sender].totalRewardsClaimed += totalRewards;
            userInfo[msg.sender].lastClaimTimestamp = block.timestamp;
            emit RewardsClaimed(msg.sender, totalRewards);
        }
    }

    /**
     * @notice Unstake a single NFT and claim rewards
     * @param tokenId Token ID to unstake
     */
    function unstakeNFT(uint256 tokenId) external nonReentrant {
        uint256 rewards = _unstakeNFT(tokenId);
        
        if (rewards > 0) {
            rewardToken.mint(msg.sender, rewards);
            userInfo[msg.sender].totalRewardsClaimed += rewards;
            userInfo[msg.sender].lastClaimTimestamp = block.timestamp;
            emit RewardsClaimed(msg.sender, rewards);
        }
    }

    /**
     * @notice Claim rewards for all staked NFTs without unstaking
     */
    function claimRewards() external nonReentrant {
        uint256 totalRewards = 0;
        uint256[] memory stakedTokenIds = userInfo[msg.sender].stakedTokens;
        
        for (uint256 i = 0; i < stakedTokenIds.length; ++i) {
            uint256 tokenId = stakedTokenIds[i];
            if (isStaked[tokenId] && stakedTokens[tokenId].owner == msg.sender) {
                uint256 rewards = _calculateRewards(tokenId);
                if (rewards > 0) {
                    stakedTokens[tokenId].rewardDebt += rewards;
                    totalRewards += rewards;
                }
            }
        }

        if (totalRewards == 0) revert NoRewardsToClaim();

        rewardToken.mint(msg.sender, totalRewards);
        userInfo[msg.sender].totalRewardsClaimed += totalRewards;
        userInfo[msg.sender].lastClaimTimestamp = block.timestamp;
        
        emit RewardsClaimed(msg.sender, totalRewards);
    }

    /**
     * @notice Emergency withdraw NFTs without rewards (only when enabled)
     * @param tokenIds Array of token IDs to emergency withdraw
     */
    function emergencyWithdraw(uint256[] calldata tokenIds) external nonReentrant {
        if (!emergencyWithdrawEnabled) revert EmergencyWithdrawNotEnabled();
        
        for (uint256 i = 0; i < tokenIds.length; ++i) {
            uint256 tokenId = tokenIds[i];
            if (isStaked[tokenId] && stakedTokens[tokenId].owner == msg.sender) {
                _removeFromUserStakedTokens(msg.sender, tokenId);
                
                delete stakedTokens[tokenId];
                isStaked[tokenId] = false;
                totalStaked--;
                
                nftContract.safeTransferFrom(address(this), msg.sender, tokenId);
                emit NFTUnstaked(msg.sender, tokenId, block.timestamp);
            }
        }
    }

    /**
     * @notice Get pending rewards for a specific token
     * @param tokenId Token ID to check rewards for
     * @return rewards Pending reward amount
     */
    function getPendingRewards(uint256 tokenId) external view returns (uint256 rewards) {
        if (!isStaked[tokenId]) return 0;
        return _calculateRewards(tokenId);
    }

    /**
     * @notice Get total pending rewards for a user
     * @param user User address to check rewards for
     * @return totalRewards Total pending reward amount
     */
    function getTotalPendingRewards(address user) external view returns (uint256 totalRewards) {
        uint256[] memory stakedTokenIds = userInfo[user].stakedTokens;
        
        for (uint256 i = 0; i < stakedTokenIds.length; ++i) {
            uint256 tokenId = stakedTokenIds[i];
            if (isStaked[tokenId] && stakedTokens[tokenId].owner == user) {
                totalRewards += _calculateRewards(tokenId);
            }
        }
    }

    /**
     * @notice Get user's staked token IDs
     * @param user User address
     * @return tokenIds Array of staked token IDs
     */
    function getUserStakedTokens(address user) external view returns (uint256[] memory) {
        return userInfo[user].stakedTokens;
    }

    /**
     * @notice Get comprehensive user staking information
     * @param user User address
     * @return stakedTokenIds Array of staked token IDs
     * @return totalClaimed Total rewards claimed by user
     * @return pendingRewards Total pending rewards
     */
    function getUserInfo(address user) 
        external 
        view 
        returns (
            uint256[] memory stakedTokenIds,
            uint256 totalClaimed,
            uint256 pendingRewards
        ) 
    {
        UserInfo memory info = userInfo[user];
        stakedTokenIds = info.stakedTokens;
        totalClaimed = info.totalRewardsClaimed;
        
        // Calculate pending rewards
        for (uint256 i = 0; i < stakedTokenIds.length; ++i) {
            uint256 tokenId = stakedTokenIds[i];
            if (isStaked[tokenId] && stakedTokens[tokenId].owner == user) {
                pendingRewards += _calculateRewards(tokenId);
            }
        }
    }

    // Admin Functions

    /**
     * @notice Update the base reward rate (only owner)
     * @param _newRate New reward rate per second per NFT
     */
    function updateRewardRate(uint256 _newRate) external onlyOwner {
        if (_newRate == 0) revert InvalidRewardRate();
        
        uint256 oldRate = baseRewardRate;
        baseRewardRate = _newRate;
        
        emit RewardRateUpdated(oldRate, _newRate);
    }

    /**
     * @notice Update minimum staking period (only owner)
     * @param _newPeriod New minimum staking period in seconds
     */
    function updateMinimumStakingPeriod(uint256 _newPeriod) external onlyOwner {
        if (_newPeriod == 0) revert InvalidStakingPeriod();
        
        uint256 oldPeriod = minimumStakingPeriod;
        minimumStakingPeriod = _newPeriod;
        
        emit StakingPeriodUpdated(oldPeriod, _newPeriod);
    }

    /**
     * @notice Update bonus configuration (only owner)
     * @param _maxBonusPeriod Maximum period for bonus calculation
     * @param _bonusMultiplier Bonus multiplier in basis points
     */
    function updateBonusConfig(uint256 _maxBonusPeriod, uint256 _bonusMultiplier) external onlyOwner {
        if (_maxBonusPeriod == 0 || _bonusMultiplier > 10000) revert InvalidBonusConfig();
        
        maximumBonusPeriod = _maxBonusPeriod;
        bonusMultiplier = _bonusMultiplier;
        
        emit BonusConfigUpdated(_maxBonusPeriod, _bonusMultiplier);
    }

    /**
     * @notice Toggle emergency withdraw functionality (only owner)
     * @param _enabled Whether emergency withdraw should be enabled
     */
    function toggleEmergencyWithdraw(bool _enabled) external onlyOwner {
        emergencyWithdrawEnabled = _enabled;
        emit EmergencyWithdrawToggled(_enabled);
    }

    /**
     * @notice Pause staking operations (only owner)
     */
    function pause() external onlyOwner {
        _pause();
    }

    /**
     * @notice Unpause staking operations (only owner)
     */
    function unpause() external onlyOwner {
        _unpause();
    }

    // Internal Functions

    /**
     * @dev Internal function to stake an NFT
     * @param tokenId Token ID to stake
     */
    function _stakeNFT(uint256 tokenId) internal {
        if (isStaked[tokenId]) revert TokenAlreadyStaked();
        
        // Transfer NFT to this contract
        nftContract.safeTransferFrom(msg.sender, address(this), tokenId);
        
        // Create stake info
        stakedTokens[tokenId] = StakeInfo({
            owner: msg.sender,
            tokenId: tokenId,
            timestamp: block.timestamp,
            rewardDebt: 0
        });
        
        // Update mappings
        isStaked[tokenId] = true;
        userInfo[msg.sender].stakedTokens.push(tokenId);
        totalStaked++;
        
        emit NFTStaked(msg.sender, tokenId, block.timestamp);
    }

    /**
     * @dev Internal function to unstake an NFT
     * @param tokenId Token ID to unstake
     * @return rewards Amount of rewards earned
     */
    function _unstakeNFT(uint256 tokenId) 
        internal 
        tokenMustBeStaked(tokenId)
        onlyTokenOwner(tokenId)
        returns (uint256 rewards) 
    {
        StakeInfo memory stakeInfo = stakedTokens[tokenId];
        
        // Check minimum staking period
        if (block.timestamp < stakeInfo.timestamp + minimumStakingPeriod) {
            revert MinimumStakingPeriodNotMet();
        }
        
        // Calculate rewards
        rewards = _calculateRewards(tokenId);
        
        // Remove from user's staked tokens
        _removeFromUserStakedTokens(msg.sender, tokenId);
        
        // Clean up storage
        delete stakedTokens[tokenId];
        isStaked[tokenId] = false;
        totalStaked--;
        
        // Transfer NFT back to owner
        nftContract.safeTransferFrom(address(this), msg.sender, tokenId);
        
        emit NFTUnstaked(msg.sender, tokenId, block.timestamp);
    }

    /**
     * @dev Calculate rewards for a staked NFT
     * @param tokenId Token ID to calculate rewards for
     * @return rewards Calculated reward amount
     */
    function _calculateRewards(uint256 tokenId) internal view returns (uint256 rewards) {
        if (!isStaked[tokenId]) return 0;
        
        StakeInfo memory stakeInfo = stakedTokens[tokenId];
        uint256 stakingDuration = block.timestamp - stakeInfo.timestamp;
        
        // Base rewards
        rewards = stakingDuration * baseRewardRate;
        
        // Apply bonus for long-term staking
        if (stakingDuration >= maximumBonusPeriod) {
            rewards = rewards + (rewards * bonusMultiplier) / 10000;
        } else {
            // Proportional bonus
            uint256 bonusRatio = (stakingDuration * bonusMultiplier) / maximumBonusPeriod;
            rewards = rewards + (rewards * bonusRatio) / 10000;
        }
        
        // Subtract already claimed rewards
        if (rewards > stakeInfo.rewardDebt) {
            rewards -= stakeInfo.rewardDebt;
        } else {
            rewards = 0;
        }
    }

    /**
     * @dev Remove a token ID from user's staked tokens array
     * @param user User address
     * @param tokenId Token ID to remove
     */
    function _removeFromUserStakedTokens(address user, uint256 tokenId) internal {
        uint256[] storage userTokens = userInfo[user].stakedTokens;
        uint256 length = userTokens.length;
        
        for (uint256 i = 0; i < length; ++i) {
            if (userTokens[i] == tokenId) {
                userTokens[i] = userTokens[length - 1];
                userTokens.pop();
                break;
            }
        }
    }

    /**
     * @dev Required by IERC721Receiver to accept NFT transfers
     */
    function onERC721Received(
        address,
        address,
        uint256,
        bytes calldata
    ) external pure override returns (bytes4) {
        return IERC721Receiver.onERC721Received.selector;
    }
}