// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {RebaseToken} from "../src/RebaseToken.sol";

contract Vault {
    error Vault_ZeroAmountCannotBeDeposited(address sender);
    error Vault_ZeroAmountCannotBeRedeem(address redeemer);
    error Vault_RedeemFailed(address redeemer, uint256 amount);

    event depositedMoney(address indexed sender, uint256 indexed amount);
    event redeemedCollateral(address indexed redeemer, uint256 indexed amount);

    RebaseToken private rebaseToken;

    constructor(address _rebaseToken) {
        rebaseToken = RebaseToken(_rebaseToken);
    }

    // Allow the vault to accept plain ETH transfers (used in tests to top-up rewards)
    receive() external payable {}

    fallback() external payable {}

    
    function getRebaseTokenAddress() public view returns(address){
        return address(rebaseToken);
    }

    function deposit() external payable {
        uint256 amount = msg.value;
        if (amount == 0) {
            revert Vault_ZeroAmountCannotBeDeposited(msg.sender);
        }
        uint256 interestRate = rebaseToken.getInterestRate();
        rebaseToken.mintToken(msg.sender, amount,interestRate);
        emit depositedMoney(msg.sender, amount);
    }

    function redeem(uint256 _amount) external {
        if (_amount == 0) {
            revert Vault_ZeroAmountCannotBeRedeem(msg.sender);
        }

        if(_amount==type(uint256).max){
            _amount = rebaseToken.balanceOf(msg.sender);    
        }

        rebaseToken.burn(msg.sender, _amount);

        (bool success, ) = payable(msg.sender).call{value: _amount}("");

        if (!success) {
            revert Vault_RedeemFailed(msg.sender, _amount);
        }

        emit redeemedCollateral(msg.sender, _amount);
    }
}
