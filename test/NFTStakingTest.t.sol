// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console} from "forge-std/Test.sol";
import {RewardToken} from "../src/RewardToken.sol";
import {NFTStaking} from "../src/NFTStaking.sol";
import {MockNFT} from "../src/MockNFT.sol";

contract NFTStakingTest is Test {
    RewardToken public rewardToken;
    NFTStaking public nftStaking;
    MockNFT public mockNFT;
    
    address public owner = makeAddr("owner");
    address public user1 = makeAddr("user1");
    address public user2 = makeAddr("user2");
    
    uint256 public constant BASE_REWARD_RATE = 1e15; // 0.001 tokens per second
    uint256 public constant MIN_STAKING_PERIOD = 1 days;
    
    uint256[] public tokenIds;

    event NFTStaked(address indexed user, uint256 indexed tokenId, uint256 timestamp);
    event NFTUnstaked(address indexed user, uint256 indexed tokenId, uint256 timestamp);
    event RewardsClaimed(address indexed user, uint256 amount);

    function setUp() public {
        vm.prank(owner);
        mockNFT = new MockNFT();
        
        vm.prank(owner);
        rewardToken = new RewardToken(owner);
        
        vm.prank(owner);
        nftStaking = new NFTStaking(
            address(mockNFT),
            address(rewardToken),
            BASE_REWARD_RATE,
            MIN_STAKING_PERIOD,
            owner
        );
        
        // Grant minter role to staking contract
        vm.prank(owner);
        rewardToken.addMinter(address(nftStaking));
        
        // Mint test NFTs
        vm.startPrank(owner);
        for (uint256 i = 0; i < 5; i++) {
            uint256 tokenId = mockNFT.mint(user1);
            tokenIds.push(tokenId);
        }
        vm.stopPrank();
        
        // Approve staking contract
        vm.prank(user1);
        mockNFT.setApprovalForAll(address(nftStaking), true);
    }

    function testInitialState() public view {
        assertEq(address(nftStaking.nftContract()), address(mockNFT));
        assertEq(address(nftStaking.rewardToken()), address(rewardToken));
        assertEq(nftStaking.baseRewardRate(), BASE_REWARD_RATE);
        assertEq(nftStaking.minimumStakingPeriod(), MIN_STAKING_PERIOD);
        assertEq(nftStaking.totalStaked(), 0);
        assertFalse(nftStaking.emergencyWithdrawEnabled());
    }

    function testStakeSingleNFT() public {
        uint256 tokenId = tokenIds[0];
        
        vm.prank(user1);
        vm.expectEmit(true, true, false, true);
        emit NFTStaked(user1, tokenId, block.timestamp);
        nftStaking.stakeNFT(tokenId);
        
        assertTrue(nftStaking.isStaked(tokenId));
        assertEq(nftStaking.totalStaked(), 1);
        assertEq(mockNFT.ownerOf(tokenId), address(nftStaking));
        
        (address stakeOwner, uint256 stakeTokenId, uint256 timestamp, uint256 rewardDebt) = 
            nftStaking.stakedTokens(tokenId);
        assertEq(stakeOwner, user1);
        assertEq(stakeTokenId, tokenId);
        assertEq(timestamp, block.timestamp);
        assertEq(rewardDebt, 0);
    }

    function testStakeMultipleNFTs() public {
        uint256[] memory tokensToStake = new uint256[](3);
        tokensToStake[0] = tokenIds[0];
        tokensToStake[1] = tokenIds[1];
        tokensToStake[2] = tokenIds[2];
        
        vm.prank(user1);
        nftStaking.stakeNFTs(tokensToStake);
        
        assertEq(nftStaking.totalStaked(), 3);
        for (uint256 i = 0; i < 3; i++) {
            assertTrue(nftStaking.isStaked(tokensToStake[i]));
            assertEq(mockNFT.ownerOf(tokensToStake[i]), address(nftStaking));
        }
    }

    function testCannotStakeAlreadyStakedToken() public {
        uint256 tokenId = tokenIds[0];
        
        vm.startPrank(user1);
        nftStaking.stakeNFT(tokenId);
        
        vm.expectRevert(NFTStaking.TokenAlreadyStaked.selector);
        nftStaking.stakeNFT(tokenId);
        vm.stopPrank();
    }

    function testUnstakeBeforeMinimumPeriod() public {
        uint256 tokenId = tokenIds[0];
        
        vm.prank(user1);
        nftStaking.stakeNFT(tokenId);
        
        // Try to unstake immediately
        vm.prank(user1);
        vm.expectRevert(NFTStaking.MinimumStakingPeriodNotMet.selector);
        nftStaking.unstakeNFT(tokenId);
    }

    function testUnstakeAfterMinimumPeriod() public {
        uint256 tokenId = tokenIds[0];
        
        vm.prank(user1);
        nftStaking.stakeNFT(tokenId);
        
        // Fast forward past minimum staking period
        vm.warp(block.timestamp + MIN_STAKING_PERIOD + 1);
        
        uint256 expectedRewards = (MIN_STAKING_PERIOD + 1) * BASE_REWARD_RATE;
        
        vm.prank(user1);
        vm.expectEmit(true, false, false, true);
        emit RewardsClaimed(user1, expectedRewards);
        nftStaking.unstakeNFT(tokenId);
        
        assertFalse(nftStaking.isStaked(tokenId));
        assertEq(nftStaking.totalStaked(), 0);
        assertEq(mockNFT.ownerOf(tokenId), user1);
        assertEq(rewardToken.balanceOf(user1), expectedRewards);
    }

    function testClaimRewardsWithoutUnstaking() public {
        uint256 tokenId = tokenIds[0];
        
        vm.prank(user1);
        nftStaking.stakeNFT(tokenId);
        
        // Fast forward 
        uint256 timeElapsed = 2 days;
        vm.warp(block.timestamp + timeElapsed);
        
        uint256 expectedRewards = timeElapsed * BASE_REWARD_RATE;
        
        vm.prank(user1);
        vm.expectEmit(true, false, false, true);
        emit RewardsClaimed(user1, expectedRewards);
        nftStaking.claimRewards();
        
        // NFT should still be staked
        assertTrue(nftStaking.isStaked(tokenId));
        assertEq(rewardToken.balanceOf(user1), expectedRewards);
        
        // Check that reward debt is updated
        (, , , uint256 rewardDebt) = nftStaking.stakedTokens(tokenId);
        assertEq(rewardDebt, expectedRewards);
    }

    function testPendingRewardsCalculation() public {
        uint256 tokenId = tokenIds[0];
        
        vm.prank(user1);
        nftStaking.stakeNFT(tokenId);
        
        uint256 timeElapsed = 3600; // 1 hour
        vm.warp(block.timestamp + timeElapsed);
        
        uint256 pendingRewards = nftStaking.getPendingRewards(tokenId);
        uint256 expectedRewards = timeElapsed * BASE_REWARD_RATE;
        
        assertEq(pendingRewards, expectedRewards);
    }

    function testBonusRewards() public {
        uint256 tokenId = tokenIds[0];
        
        vm.prank(user1);
        nftStaking.stakeNFT(tokenId);
        
        // Fast forward to maximum bonus period (1 year default)
        vm.warp(block.timestamp + 365 days);
        
        uint256 pendingRewards = nftStaking.getPendingRewards(tokenId);
        uint256 baseRewards = 365 days * BASE_REWARD_RATE;
        uint256 bonusRewards = (baseRewards * 5000) / 10000; // 50% bonus
        uint256 expectedTotal = baseRewards + bonusRewards;
        
        assertEq(pendingRewards, expectedTotal);
    }

    function testGetUserInfo() public {
        uint256[] memory tokensToStake = new uint256[](2);
        tokensToStake[0] = tokenIds[0];
        tokensToStake[1] = tokenIds[1];
        
        vm.prank(user1);
        nftStaking.stakeNFTs(tokensToStake);
        
        vm.warp(block.timestamp + 1 days);
        
        (uint256[] memory stakedTokens, uint256 totalClaimed, uint256 pendingRewards) = 
            nftStaking.getUserInfo(user1);
        
        assertEq(stakedTokens.length, 2);
        assertEq(stakedTokens[0], tokenIds[0]);
        assertEq(stakedTokens[1], tokenIds[1]);
        assertEq(totalClaimed, 0);
        assertGt(pendingRewards, 0);
    }

    function testEmergencyWithdraw() public {
        uint256 tokenId = tokenIds[0];
        
        vm.prank(user1);
        nftStaking.stakeNFT(tokenId);
        
        // Enable emergency withdraw
        vm.prank(owner);
        nftStaking.toggleEmergencyWithdraw(true);
        
        uint256[] memory tokensToWithdraw = new uint256[](1);
        tokensToWithdraw[0] = tokenId;
        
        vm.prank(user1);
        nftStaking.emergencyWithdraw(tokensToWithdraw);
        
        assertFalse(nftStaking.isStaked(tokenId));
        assertEq(mockNFT.ownerOf(tokenId), user1);
        assertEq(rewardToken.balanceOf(user1), 0); // No rewards in emergency withdraw
    }

    function testEmergencyWithdrawDisabled() public {
        uint256 tokenId = tokenIds[0];
        
        vm.prank(user1);
        nftStaking.stakeNFT(tokenId);
        
        uint256[] memory tokensToWithdraw = new uint256[](1);
        tokensToWithdraw[0] = tokenId;
        
        vm.prank(user1);
        vm.expectRevert(NFTStaking.EmergencyWithdrawNotEnabled.selector);
        nftStaking.emergencyWithdraw(tokensToWithdraw);
    }

    function testOnlyOwnerFunctions() public {
        // Test updateRewardRate
        vm.prank(user1);
        vm.expectRevert();
        nftStaking.updateRewardRate(2e15);
        
        vm.prank(owner);
        nftStaking.updateRewardRate(2e15);
        assertEq(nftStaking.baseRewardRate(), 2e15);
        
        // Test pause/unpause
        vm.prank(user1);
        vm.expectRevert();
        nftStaking.pause();
        
        vm.prank(owner);
        nftStaking.pause();
        assertTrue(nftStaking.paused());
        
        vm.prank(owner);
        nftStaking.unpause();
        assertFalse(nftStaking.paused());
    }

    function testPausedStaking() public {
        vm.prank(owner);
        nftStaking.pause();
        
        vm.prank(user1);
        vm.expectRevert();
        nftStaking.stakeNFT(tokenIds[0]);
    }

    function testRevertConditions() public {
        // Test invalid constructor parameters
        vm.expectRevert(NFTStaking.ZeroAddress.selector);
        new NFTStaking(address(0), address(rewardToken), BASE_REWARD_RATE, MIN_STAKING_PERIOD, owner);
        
        vm.expectRevert(NFTStaking.InvalidRewardRate.selector);
        new NFTStaking(address(mockNFT), address(rewardToken), 0, MIN_STAKING_PERIOD, owner);
    }

    function testUnauthorizedAccess() public {
        uint256 tokenId = tokenIds[0];
        
        vm.prank(user1);
        nftStaking.stakeNFT(tokenId);
        
        vm.warp(block.timestamp + MIN_STAKING_PERIOD + 1);
        
        // user2 tries to unstake user1's token
        vm.prank(user2);
        vm.expectRevert(NFTStaking.NotTokenOwner.selector);
        nftStaking.unstakeNFT(tokenId);
    }
}