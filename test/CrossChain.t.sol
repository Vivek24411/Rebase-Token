// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console} from "forge-std/Test.sol";
import {CCIPLocalSimulatorFork, Register} from "@chainlink-local/src/ccip/CCIPLocalSimulatorFork.sol";
import {RebaseToken} from "../src/RebaseToken.sol";
import {Vault} from "../src/Vault.sol";
import {RebaseTokenPool} from "../src/RebaseTokenPool.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {TokenPool, RateLimiter} from "@ccip/contracts/src/v0.8/ccip/pools/TokenPool.sol";

contract CrossChainTest is Test {
    uint256 sepoliaFork;
    uint256 arbSepoliaFork;
    CCIPLocalSimulatorFork ccipLocalSimulatorFork;
    RebaseToken rebaseTokenSepolia;
    Vault vaultSepolia;
    RebaseTokenPool rebaseTokenPoolSepolia;
    Register.NetworkDetails networkDetailsSepolia;
    RebaseToken rebaseTokenArbSepolia;
    Vault vaultArbSepolia;
    RebaseTokenPool rebaseTokenPoolArbSepolia;
    Register.NetworkDetails networkDetailsArbSepolia;
    address owner = makeAddr("owner");
    address user = makeAddr("user");

    function setUp() external {
        sepoliaFork = vm.createSelectFork("sepolia"); //It establishes our primary working environment on a fork of Sepolia.
        arbSepoliaFork = vm.createFork("arb-sepolia"); //It creates a secondary environment based on Arbitrum Sepolia.
        ccipLocalSimulatorFork = new CCIPLocalSimulatorFork(); //setUp() Behavior: Remember that the setUp() function runs before every individual test function within your test contract. This means each test starts with freshly created forks and a newly deployed (but persistent across those fresh forks) CCIPLocalSimulatorFork instance. This provides excellent test isolation.
        vm.makePersistent(address(ccipLocalSimulatorFork)); //Critically, it uses vm.makePersistent to ensure that this single instance of CCIPLocalSimulatorFork is accessible with the same address and state on both the Sepolia and Arbitrum Sepolia forks. This shared simulator is what will enable us to test message passing between them.

        vm.startPrank(owner);
        networkDetailsSepolia = ccipLocalSimulatorFork.getNetworkDetails(
            block.chainid
        );
        rebaseTokenSepolia = new RebaseToken();
        vaultSepolia = new Vault(address(rebaseTokenSepolia));
        rebaseTokenPoolSepolia = new RebaseTokenPool(
            address(rebaseTokenSepolia),
            new address[](0),
            networkDetailsSepolia.rmnProxyAddress,
            networkDetailsSepolia.routerAddress
        );
        rebaseTokenSepolia.grantMintAndBurnRole(address(vaultSepolia));
        rebaseTokenSepolia.grantMintAndBurnRole(
            address(rebaseTokenPoolSepolia)
        );
        vm.stopPrank();

        vm.selectFork(arbSepoliaFork);
        vm.startPrank(owner);
        networkDetailsArbSepolia = ccipLocalSimulatorFork.getNetworkDetails(
            block.chainid
        );
        rebaseTokenArbSepolia = new RebaseToken();
        vaultArbSepolia = new Vault(address(rebaseTokenArbSepolia));
        rebaseTokenPoolArbSepolia = new RebaseTokenPool(
            address(rebaseTokenArbSepolia),
            new address[](0),
            networkDetailsArbSepolia.rmnProxyAddress,
            networkDetailsArbSepolia.routerAddress
        );
        rebaseTokenSepolia.grantMintAndBurnRole(address(vaultArbSepolia));
        rebaseTokenSepolia.grantMintAndBurnRole(
            address(rebaseTokenPoolArbSepolia)
        );

        configureTokenPool(
            sepoliaFork,
            address(rebaseTokenPoolSepolia),
            networkDetailsArbSepolia.chainSelector,
            address(rebaseTokenPoolArbSepolia),
            address(rebaseTokenArbSepolia)
        );
        configureTokenPool(
            arbSepoliaFork,
            address(rebaseTokenPoolArbSepolia),
            networkDetailsSepolia.chainSelector,
            address(rebaseTokenPoolSepolia),
            address(rebaseTokenSepolia)
        );

        vm.stopPrank();
    }

    function configureTokenPool(
        uint256 fork,
        address localTokenPool,
        uint64 remoteChainSelector,
        address remotePoolAdd,
        address remoteTokenAdd
    ) public {
        vm.selectFork(fork);

    bytes[] memory remotePoolAddresses = new bytes[](1);
        remotePoolAddresses[0] = abi.encode(remotePoolAdd);
    uint64[] memory remoteChainSelectorsToRemove = new uint64[](0);
    TokenPool.ChainUpdate[] memory chainsToAdd = new TokenPool.ChainUpdate[](1);
        chainsToAdd[0] = TokenPool.ChainUpdate({
            remoteChainSelector: remoteChainSelector,
            remotePoolAddresses: remotePoolAddresses,
            remoteTokenAddress: abi.encode(remoteTokenAdd),
            outboundRateLimiterConfig: RateLimiter.Config({
                isEnabled: false,
                capacity: 0,
                rate: 0
            }),
            inboundRateLimiterConfig: RateLimiter.Config({
                isEnabled: false,
                capacity: 0,
                rate: 0
            })
        });
        TokenPool(localTokenPool).applyChainUpdates(
            remoteChainSelectorsToRemove,
            chainsToAdd
        );
    }
}
