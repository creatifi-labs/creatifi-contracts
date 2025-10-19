// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC1155} from "@openzeppelin/contracts/token/ERC1155/ERC1155.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

contract RewardNFT is ERC1155, AccessControl {
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    error Soulbound();

    mapping(uint256 => string) private tokenUris;

    event RewardMinted(address indexed to, uint256 indexed id, uint256 amount);
    event RewardURISet(uint256 indexed id, string uri);

    constructor(string memory baseURI, address admin) ERC1155(baseURI) {
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
    }

    /* ------------------------ Mint & URI ------------------------ */

    function mint(address to, uint256 id, uint256 amount, bytes calldata data)
        external
        onlyRole(MINTER_ROLE)
    {
        _mint(to, id, amount, data);
        emit RewardMinted(to, id, amount);
    }

    function setTokenURI(uint256 id, string calldata newUri)
        external
        onlyRole(MINTER_ROLE)
    {
        tokenUris[id] = newUri;
        emit RewardURISet(id, newUri);
    }

    function uri(uint256 id) public view override returns (string memory) {
        string memory custom = tokenUris[id];
        return bytes(custom).length != 0 ? custom : super.uri(id);
    }

    /* -------------------- Soulbound enforcement -------------------- */

    // Blok semua transfer peer-to-peer: hanya allow mint (from=0) & burn (to=0).
    function _update(
        address from,
        address to,
        uint256[] memory ids,
        uint256[] memory values
    ) internal virtual override {
        // jika bukan mint dan bukan burn → tolak
        if (from != address(0) && to != address(0)) revert Soulbound();
        super._update(from, to, ids, values);
    }

    // Matikan approval global
    function setApprovalForAll(address /*operator*/, bool /*approved*/) public pure override {
        revert Soulbound();
    }

    // Matikan fungsi transfer OZ (single & batch) agar jelas di runtime
    function safeTransferFrom(address, address, uint256, uint256, bytes memory) public pure override {
        revert Soulbound();
    }
    function safeBatchTransferFrom(address, address, uint256[] memory, uint256[] memory, bytes memory)
        public
        pure
        override
    {
        revert Soulbound();
    }

    /* ------------------------- Optional burn ------------------------ */
    // Jika kamu ingin pemegang bisa "hapus" (mis. privasi), aktifkan ini:
    function burn(uint256 id, uint256 amount) external {
        _burn(msg.sender, id, amount); // burn = to=0 → lolos SBT rule
    }

    function supportsInterface(bytes4 iid)
        public
        view
        override(ERC1155, AccessControl)
        returns (bool)
    {
        return super.supportsInterface(iid);
    }
}