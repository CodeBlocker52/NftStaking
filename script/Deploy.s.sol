// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {RewardToken} from "../src/RewardToken.sol";
import {NFTStaking} from "../src/NFTStaking.sol";
import {MockNFT} from "../src/MockNFT.sol";
import {HelperConfig} from "./HelperConfig.s.sol";

contract DeployScript is Script {
    RewardToken public rewardToken;
    NFTStaking public nftStaking;
    MockNFT public mockNFT;
    HelperConfig public helperConfig;

    function run() external returns (RewardToken, NFTStaking, MockNFT, HelperConfig) {
        helperConfig = new HelperConfig();
       HelperConfig.NetworkConfig memory config = helperConfig.getActiveNetworkConfig();

        vm.startBroadcast(config.deployer);

        // Deploy MockNFT (for testing - remove in production)
        mockNFT = new MockNFT();
        console.log("MockNFT deployed at:", address(mockNFT));

        // Deploy RewardToken
        rewardToken = new RewardToken(config.deployer);
        console.log("RewardToken deployed at:", address(rewardToken));

        // Deploy NFTStaking
        nftStaking = new NFTStaking(
            address(mockNFT),
            address(rewardToken),
            config.baseRewardRate,
            config.minimumStakingPeriod,
            config.deployer
        );
        console.log("NFTStaking deployed at:", address(nftStaking));

        // Grant minter role to staking contract
        rewardToken.addMinter(address(nftStaking));
        console.log("Minter role granted to NFTStaking contract");

        // Mint some test NFTs (remove in production)
        if (block.chainid != 1) { // Not mainnet
            mockNFT.mintBatch(config.deployer, 10);
            console.log("Minted 10 test NFTs to deployer");
        }

        vm.stopBroadcast();

        return (rewardToken, nftStaking, mockNFT, helperConfig);
    }
}