// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console} from "forge-std/Test.sol";
import {DeployScript} from "../script/Deploy.s.sol";
import {RewardToken} from "../src/RewardToken.sol";
import {NFTStaking} from "../src/NFTStaking.sol";
import {MockNFT} from "../src/MockNFT.sol";
import {HelperConfig} from "../script/HelperConfig.s.sol";

contract IntegrationTest is Test {
    DeployScript public deployScript;
    RewardToken public rewardToken;
    NFTStaking public nftStaking;
    MockNFT public mockNFT;
    HelperConfig public helperConfig;
    
    address public deployer;
    address public user1 = makeAddr("user1");
    address public user2 = makeAddr("user2");
    
    function setUp() public {
        deployScript = new DeployScript();
        (rewardToken, nftStaking, mockNFT, helperConfig) = deployScript.run();
        
        HelperConfig.NetworkConfig memory config = helperConfig.getActiveNetworkConfig();
        deployer = config.deployer;
        
        // Transfer some NFTs to test users
        vm.startPrank(deployer);
        for (uint256 i = 10; i < 15; i++) {
            uint256 tokenId = mockNFT.mint(user1);
            mockNFT.transferFrom(deployer, user1, tokenId);
        }
        for (uint256 i = 15; i < 20; i++) {
            uint256 tokenId = mockNFT.mint(user2);
            mockNFT.transferFrom(deployer, user2, tokenId);
        }
        vm.stopPrank();
        
        // Users approve staking contract
        vm.prank(user1);
        mockNFT.setApprovalForAll(address(nftStaking), true);
        
        vm.prank(user2);
        mockNFT.setApprovalForAll(address(nftStaking), true);
    }

    function testFullStakingLifecycle() public {
        // User1 stakes multiple NFTs
        uint256[] memory user1Tokens = new uint256[](3);
        user1Tokens[0] = 10;
        user1Tokens[1] = 11;
        user1Tokens[2] = 12;
        
        vm.prank(user1);
        nftStaking.stakeNFTs(user1Tokens);
        
        // User2 stakes different NFTs
        uint256[] memory user2Tokens = new uint256[](2);
        user2Tokens[0] = 15;
        user2Tokens[1] = 16;
        
        vm.prank(user2);
        nftStaking.stakeNFTs(user2Tokens);
        
        assertEq(nftStaking.totalStaked(), 5);
        
        // Fast forward and claim rewards
        vm.warp(block.timestamp + 2 days);
        
        uint256 user1PendingBefore = nftStaking.getTotalPendingRewards(user1);
        uint256 user2PendingBefore = nftStaking.getTotalPendingRewards(user2);
        
        assertGt(user1PendingBefore, user2PendingBefore); // user1 has more staked
        
        // Users claim rewards
        vm.prank(user1);
        nftStaking.claimRewards();
        
        vm.prank(user2);
        nftStaking.claimRewards();
        
        assertEq(rewardToken.balanceOf(user1), user1PendingBefore);
        assertEq(rewardToken.balanceOf(user2), user2PendingBefore);
        
        // Fast forward past minimum staking period and unstake
        vm.warp(block.timestamp + nftStaking.minimumStakingPeriod());
        
        vm.prank(user1);
        nftStaking.unstakeNFTs(user1Tokens);
        
        vm.prank(user2);
        nftStaking.unstakeNFT(15);
        
        assertEq(nftStaking.totalStaked(), 1); // user2 still has 1 staked
        
        // Verify NFTs returned to owners
        for (uint256 i = 0; i < user1Tokens.length; i++) {
            assertEq(mockNFT.ownerOf(user1Tokens[i]), user1);
        }
        assertEq(mockNFT.ownerOf(15), user2);
    }

    function testLongTermStakingWithBonus() public {
        uint256 tokenId = 10;
        
        vm.prank(user1);
        nftStaking.stakeNFT(tokenId);
        
        // Fast forward to get maximum bonus (1 year)
        vm.warp(block.timestamp + 365 days);
        
        uint256 pendingRewards = nftStaking.getPendingRewards(tokenId);
        
        // Calculate expected rewards with bonus
        uint256 baseRewards = 365 days * nftStaking.baseRewardRate();
        uint256 expectedBonus = (baseRewards * 5000) / 10000; // 50% bonus
        uint256 expectedTotal = baseRewards + expectedBonus;
        
        assertEq(pendingRewards, expectedTotal);
        
        // Claim and verify
        vm.prank(user1);
        nftStaking.claimRewards();
        
        assertEq(rewardToken.balanceOf(user1), expectedTotal);
    }

    function testRewardTokenCapRespected() public {
        // This test ensures the reward token respects its cap
        uint256 maxSupply = rewardToken.cap();
        
        // Try to mint exactly at cap
        vm.prank(deployer);
        rewardToken.mint(user1, maxSupply);
        
        assertEq(rewardToken.totalSupply(), maxSupply);
        
        // Try to mint one more token - should fail
        vm.prank(deployer);
        vm.expectRevert();
        rewardToken.mint(user1, 1);
    }

    function testAdminConfigurationUpdates() public {
        uint256 newRewardRate = 2e15;
        uint256 newMinPeriod = 2 days;
        
        vm.startPrank(deployer);
        
        // Update reward rate
        nftStaking.updateRewardRate(newRewardRate);
        assertEq(nftStaking.baseRewardRate(), newRewardRate);
        
        // Update minimum staking period
        nftStaking.updateMinimumStakingPeriod(newMinPeriod);
        assertEq(nftStaking.minimumStakingPeriod(), newMinPeriod);
        
        // Update bonus configuration
        nftStaking.updateBonusConfig(180 days, 2500); // 6 months, 25% bonus
        assertEq(nftStaking.maximumBonusPeriod(), 180 days);
        assertEq(nftStaking.bonusMultiplier(), 2500);
        
        vm.stopPrank();
    }

    function testScenarioWithManyUsers() public {
        address[] memory users = new address[](5);
        for (uint256 i = 0; i < 5; i++) {
            users[i] = makeAddr(string(abi.encodePacked("user", i)));
            
            // Mint NFT to user
            vm.prank(deployer);
            uint256 tokenId = mockNFT.mint(users[i]);
            
            // User approves and stakes
            vm.startPrank(users[i]);
            mockNFT.approve(address(nftStaking), tokenId);
            nftStaking.stakeNFT(tokenId);
            vm.stopPrank();
        }
        
        assertEq(nftStaking.totalStaked(), 5);
        
        // Fast forward and check rewards distribution
        vm.warp(block.timestamp + 1 days);
        
        uint256 totalPendingRewards = 0;
        for (uint256 i = 0; i < 5; i++) {
            uint256 userRewards = nftStaking.getTotalPendingRewards(users[i]);
            totalPendingRewards += userRewards;
            
            // Each user should have roughly the same rewards (same staking duration)
            uint256 expectedRewards = 1 days * nftStaking.baseRewardRate();
            assertApproxEqRel(userRewards, expectedRewards, 0.01e18); // 1% tolerance
        }
    }
}