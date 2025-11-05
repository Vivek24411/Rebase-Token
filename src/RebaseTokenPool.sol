// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {TokenPool} from "@ccip/contracts/src/v0.8/ccip/pools/TokenPool.sol";
import {IERC20} from "@ccip/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/token/ERC20/IERC20.sol";
import {IRebaseToken} from "./interfaces/IRebaseToken.sol"; // Adjust path if your interface is elsewhere
import {Pool} from "@ccip/contracts/src/v0.8/ccip/libraries/Pool.sol"; // For CCIP structs

contract RebaseTokenPool is TokenPool {

    // Accept token as an address to avoid cross-import IERC20 type conflicts
    constructor(address tokenAddress, address[] memory allowlist, address rmnProxy, address router)
        TokenPool(IERC20(tokenAddress), 18, allowlist, rmnProxy, router)
    {}


    function lockOrBurn(
        Pool.LockOrBurnInV1 calldata lockOrBurnIn
    ) external returns (Pool.LockOrBurnOutV1 memory lockOrBurnOut){
        _validateLockOrBurn(lockOrBurnIn);
        IRebaseToken(address(i_token)).burn(lockOrBurnIn.originalSender,lockOrBurnIn.amount);
        uint256 interestRate = IRebaseToken(address(i_token)).getInterestRate();
        lockOrBurnOut = Pool.LockOrBurnOutV1({
            destTokenAddress: getRemoteToken(lockOrBurnIn.remoteChainSelector),
            destPoolData: abi.encode(interestRate)
        });
        
    }


    function releaseOrMint(
        Pool.ReleaseOrMintInV1 calldata releaseOrMintIn
    ) external returns (Pool.ReleaseOrMintOutV1 memory){
        _validateReleaseOrMint(releaseOrMintIn);
        uint256 interestRate = abi.decode(releaseOrMintIn.sourcePoolData,(uint256));
        IRebaseToken(address(i_token)).mintToken(releaseOrMintIn.receiver,releaseOrMintIn.amount,interestRate);
        return Pool.ReleaseOrMintOutV1({
            destinationAmount: releaseOrMintIn.amount
        });

    }
}
