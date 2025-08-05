// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";

contract HelperConfig is Script {
    struct NetworkConfig {
        uint256 baseRewardRate;
        uint256 minimumStakingPeriod;
        address deployer;
    }

    uint256 public constant DEFAULT_ANVIL_PRIVATE_KEY = 
        0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80;
    
   
    NetworkConfig private s_activeNetworkConfig;

    constructor() {
        if (block.chainid == 11155111) { // Sepolia
            s_activeNetworkConfig = getSepoliaConfig();
        } else {
            s_activeNetworkConfig = getAnvilConfig();
        }
    }

    function getSepoliaConfig() public view returns (NetworkConfig memory) {
        return NetworkConfig({
            baseRewardRate: 1e15, // 0.001 tokens per second per NFT
            minimumStakingPeriod: 1 days,
            deployer: msg.sender
        });
    }

    function getAnvilConfig() public pure returns (NetworkConfig memory) {
        return NetworkConfig({
            baseRewardRate: 1e15, // 0.001 tokens per second per NFT  
            minimumStakingPeriod: 10 minutes, // Shorter for testing
            deployer: vm.addr(DEFAULT_ANVIL_PRIVATE_KEY)
        });
    }

     function getActiveNetworkConfig() public view returns (NetworkConfig memory) {
        return s_activeNetworkConfig;
    }
}