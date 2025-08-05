// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ERC20Capped} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Capped.sol";

/**
 * @title RewardToken
 * @dev ERC20 token used as rewards for NFT staking
 * @notice This token has a maximum supply cap and supports permit functionality
 */
contract RewardToken is ERC20, ERC20Permit, ERC20Capped, Ownable {
    /// @dev Maximum supply of reward tokens (100M tokens)
    uint256 private constant MAX_SUPPLY = 100_000_000 * 10**18;

    /// @notice Event emitted when tokens are minted to a recipient
    event TokensMinted(address indexed to, uint256 amount);

    /// @notice Event emitted when minter role is granted
    event MinterAdded(address indexed minter);

    /// @notice Event emitted when minter role is revoked
    event MinterRemoved(address indexed minter);

    /// @dev Mapping to track addresses with minting privileges
    mapping(address => bool) public minters;

    error NotAuthorizedMinter();
    error ZeroAddress();

    modifier onlyMinter() {
        if (!minters[msg.sender]) revert NotAuthorizedMinter();
        _;
    }

    modifier notZeroAddress(address addr) {
        if (addr == address(0)) revert ZeroAddress();
        _;
    }

    constructor(
        address initialOwner
    ) 
        ERC20("StakingReward", "STAKE") 
        ERC20Permit("StakingReward")
        ERC20Capped(MAX_SUPPLY)
        Ownable(initialOwner)
    {
        if (initialOwner == address(0)) revert ZeroAddress();
    }

    /**
     * @notice Add a new minter address
     * @param minter Address to grant minting privileges
     */
    function addMinter(address minter) external onlyOwner notZeroAddress(minter) {
        minters[minter] = true;
        emit MinterAdded(minter);
    }

    /**
     * @notice Remove minter privileges from an address
     * @param minter Address to revoke minting privileges from
     */
    function removeMinter(address minter) external onlyOwner notZeroAddress(minter) {
        minters[minter] = false;
        emit MinterRemoved(minter);
    }

    /**
     * @notice Mint tokens to a recipient (only callable by authorized minters)
     * @param to Recipient address
     * @param amount Amount of tokens to mint
     */
    function mint(address to, uint256 amount) external onlyMinter notZeroAddress(to) {
        _mint(to, amount);
        emit TokensMinted(to, amount);
    }

    /// @dev Override required by Solidity for multiple inheritance
    function _update(address from, address to, uint256 value)
        internal
        override(ERC20, ERC20Capped)
    {
        super._update(from, to, value);
    }
}