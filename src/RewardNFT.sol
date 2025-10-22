// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import "@openzeppelin/contracts/token/ERC721/extensions/ERC721Enumerable.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

contract RewardNFT is ERC721URIStorage, ERC721Enumerable, Ownable {
    uint256 public nextTokenId;
    mapping(address => bool) public minters; // kontrak yang diizinkan mint

    constructor(string memory name, string memory symbol, address ownerAddress)
        ERC721(name, symbol)
        Ownable(ownerAddress)
    {}

    // Set kontrak yang boleh mint (biasanya ProjectFactory)
    function setMinter(address minter, bool canMint) external onlyOwner {
        minters[minter] = canMint;
    }

    // Mint NFT soulbound ke supporter
    function mintSupportNFT(address to, string memory tokenURI) external {
        require(minters[msg.sender], "Not authorized to mint");

        uint256 tokenId = nextTokenId++;
        _safeMint(to, tokenId);
        _setTokenURI(tokenId, tokenURI);
    }

    // Hook: blokir semua bentuk transfer (Soulbound)
    function _update(
        address to,
        uint256 tokenId,
        address auth
    ) internal override(ERC721, ERC721Enumerable) returns (address) {
        address from = _ownerOf(tokenId);

        // izinkan mint (from == address(0)) dan burn (to == address(0)) saja
        if (from != address(0) && to != address(0)) {
            revert("Soulbound: non-transferable");
        }

        return super._update(to, tokenId, auth);
    }

    // Override required untuk mengatasi multiple inheritance
    function _increaseBalance(address account, uint128 value)
        internal
        override(ERC721, ERC721Enumerable)
    {
        super._increaseBalance(account, value);
    }

    // Override tokenURI untuk mengatasi multiple inheritance
    function tokenURI(uint256 tokenId)
        public
        view
        override(ERC721, ERC721URIStorage)
        returns (string memory)
    {
        return super.tokenURI(tokenId);
    }

    // Override supportsInterface untuk mengatasi multiple inheritance
    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(ERC721URIStorage, ERC721Enumerable)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }
}