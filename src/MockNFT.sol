// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title MockNFT
 * @dev Mock NFT contract for testing purposes
 */
contract MockNFT is ERC721, Ownable {
    uint256 public currentTokenId;

    constructor() ERC721("MockNFT", "MNFT") Ownable(msg.sender) {}

    function mint(address to) external onlyOwner returns (uint256) {
        uint256 tokenId = currentTokenId++;
        _mint(to, tokenId);
        return tokenId;
    }

    function mintBatch(address to, uint256 amount) external onlyOwner {
        for (uint256 i = 0; i < amount; ++i) {
            _mint(to, currentTokenId++);
        }
    }
}