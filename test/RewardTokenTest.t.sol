// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console} from "forge-std/Test.sol";
import {RewardToken} from "../src/RewardToken.sol";

contract RewardTokenTest is Test {
    RewardToken public rewardToken;
    address public owner = makeAddr("owner");
    address public minter = makeAddr("minter");
    address public user = makeAddr("user");

    event MinterAdded(address indexed minter);
    event MinterRemoved(address indexed minter);
    event TokensMinted(address indexed to, uint256 amount);

    function setUp() public {
        vm.prank(owner);
        rewardToken = new RewardToken(owner);
    }

    function testInitialState() public view  {
        assertEq(rewardToken.name(), "StakingReward");
        assertEq(rewardToken.symbol(), "STAKE");
        assertEq(rewardToken.owner(), owner);
        assertEq(rewardToken.cap(), 100_000_000 * 10**18);
        assertEq(rewardToken.totalSupply(), 0);
    }

    function testAddMinter() public {
        vm.prank(owner);
        vm.expectEmit(true, false, false, false);
        emit MinterAdded(minter);
        rewardToken.addMinter(minter);
        
        assertTrue(rewardToken.minters(minter));
    }

    function testRemoveMinter() public {
        vm.startPrank(owner);
        rewardToken.addMinter(minter);
        
        vm.expectEmit(true, false, false, false);
        emit MinterRemoved(minter);
        rewardToken.removeMinter(minter);
        vm.stopPrank();
        
        assertFalse(rewardToken.minters(minter));
    }

    function testOnlyOwnerCanAddMinter() public {
        vm.prank(user);
        vm.expectRevert();
        rewardToken.addMinter(minter);
    }

    function testMintTokens() public {
        vm.prank(owner);
        rewardToken.addMinter(minter);
        
        vm.prank(minter);
        vm.expectEmit(true, false, false, true);
        emit TokensMinted(user, 1000e18);
        rewardToken.mint(user, 1000e18);
        
        assertEq(rewardToken.balanceOf(user), 1000e18);
        assertEq(rewardToken.totalSupply(), 1000e18);
    }

    function testOnlyMinterCanMint() public {
        vm.prank(user);
        vm.expectRevert(RewardToken.NotAuthorizedMinter.selector);
        rewardToken.mint(user, 1000e18);
    }

    function testCannotMintAboveCap() public {
        vm.prank(owner);
        rewardToken.addMinter(minter);
        
        vm.prank(minter);
        vm.expectRevert();
        rewardToken.mint(user, 100_000_001 * 10**18);
    }

    function testZeroAddressValidation() public {
        vm.prank(owner);
        vm.expectRevert(RewardToken.ZeroAddress.selector);
        rewardToken.addMinter(address(0));
    }
}