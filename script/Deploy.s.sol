// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/RewardNFT.sol";
import "../src/ReputationManager.sol";
import "../src/ProjectFactory.sol";

contract DeployScript is Script {
    function run() external {
        // Ambil private key dari environment variable
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        vm.startBroadcast(deployerPrivateKey);
        console.log("Deploying contracts from:", deployer);

        // 1. Deploy RewardNFT
        RewardNFT rewardNFT = new RewardNFT(
            "CreatiFi Soulbound",
            "CFI",
            deployer
        );
        console.log("RewardNFT deployed at:", address(rewardNFT));

        // 2. Deploy ReputationManager
        ReputationManager reputationManager = new ReputationManager(deployer);
        console.log("ReputationManager deployed at:", address(reputationManager));

        // 3. Deploy ProjectFactory
        ProjectFactory factory = new ProjectFactory(
            address(rewardNFT),
            address(reputationManager),
            deployer
        );
        console.log("ProjectFactory deployed at:", address(factory));

        // 4. Set izin antar kontrak
        rewardNFT.setMinter(address(factory), true);
        reputationManager.setFactory(address(factory));

        console.log("Factory authorized as NFT minter and linked to ReputationManager");

        vm.stopBroadcast();

        console.log("Deployment complete.");
        console.log("RewardNFT address:", address(rewardNFT));
        console.log("ReputationManager address:", address(reputationManager));
        console.log("ProjectFactory address:", address(factory));
    }
}
