// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

contract RebaseToken is ERC20, Ownable, AccessControl {
    error RebaseToken_InterestRateCanOnlyDecrease(
        uint256 newInterestRate,
        uint256 s_globalInterestRate
    );

    event InterestRateSet(uint256 newInterestRate);

    constructor() ERC20("RebaseToken", "RBT") Ownable(msg.sender) {}

    uint256 private constant PRECISIONFACTOR = 1e18;
    uint256 public s_globalInterestRate = 5e10;
    mapping(address => uint256) s_userInterestRate;
    mapping(address => uint256) s_userLastUpdatedTimeStamp;
    bytes32 public constant MINT_AND_BURN_ROLE =
        keccak256("MINT_AND_BURN_ROLE");

    function grantMintAndBurnRole(address _account) external onlyOwner {
        _grantRole(MINT_AND_BURN_ROLE, _account);
    }

    function setInterestRate(uint256 _newInterestRate) public onlyOwner {
        if (_newInterestRate >= s_globalInterestRate) {
            revert RebaseToken_InterestRateCanOnlyDecrease(
                _newInterestRate,
                s_globalInterestRate
            );
        }

        s_globalInterestRate = _newInterestRate;
        emit InterestRateSet(_newInterestRate);
    }

    function getUserInterestRate() external view returns (uint256 interestRate) {
        interestRate = s_userInterestRate[msg.sender];
        return interestRate;
    }

    function getInterestRate() external view returns(uint256){
        return s_globalInterestRate;
    }

    function balanceOf(
        address _user
    ) public view override returns (uint256 balance) {
        uint256 principalBalance = super.balanceOf(_user);
        uint256 growthFactor = _calculateGrowthFactor(_user);

        // Handle potential rounding issues with high precision
        if (principalBalance > 0 && growthFactor > 0) {
            balance = (principalBalance * growthFactor) / PRECISIONFACTOR;
        } else {
            balance = principalBalance;
        }

        return balance;
    }

    function _calculateGrowthFactor(
        address _user
    ) internal view returns (uint256 growthFactor) {
        uint256 interestRate = s_userInterestRate[_user];
        // If timestamp has never been set, use current timestamp to avoid overflow
        uint256 lastUpdated = s_userLastUpdatedTimeStamp[_user] == 0
            ? block.timestamp
            : s_userLastUpdatedTimeStamp[_user];
        uint256 timeElapsedSinceLastInterestCalculated = block.timestamp -
            lastUpdated;

        // Calculate with checked arithmetic to avoid overflow
        // PRECISIONFACTOR is 1e18, make sure we don't overflow in the multiplication
        if (interestRate > 0 && timeElapsedSinceLastInterestCalculated > 0) {
            // Check if multiplication would overflow
            uint256 MAX_UINT = type(uint256).max;
            require(
                interestRate <=
                    MAX_UINT / timeElapsedSinceLastInterestCalculated,
                "Growth factor calculation would overflow"
            );
        }

        growthFactor =
            PRECISIONFACTOR +
            (interestRate * timeElapsedSinceLastInterestCalculated);
        return growthFactor;
    }

    function mintToken(
        address _to,
        uint256 _amount,
        uint256 _interestRate
    ) public onlyRole(MINT_AND_BURN_ROLE) {
        //totalsupply still returns principal minted tokens as it very hard to clauclate prinicpal + not minted tokens due to interest ans for tnat it woudl need to loop all users baalcne of fucntino and get the sum.
        _mintAccruedInterest(_to); //if someone contantly mints small amount of tokens then the interest is calcualted compundly for them insted of linearly, but if in terest decrease you will vet decrease glocalinterets whil in burn interdt calcualted compundlu nether decreased globalinterestapplies if constantly small amount is burned.
        s_userInterestRate[_to] = _interestRate;
        // s_userLastUpdatedTimeStamp[_to] = block.timestamp; // Initialize the last updated timestamp
        _mint(_to, _amount);
    }

    function _mintAccruedInterest(address _to) internal {
        uint256 balanceWithInterest = balanceOf(_to);
        uint256 onChainBalance = ERC20.balanceOf(_to);
        uint256 interestBalance = balanceWithInterest - onChainBalance;

        if (interestBalance > 0) {
            _mint(_to, interestBalance); //dont need to emit event as the _mint function is alrealdy the standard emit event form address 0X0 to _to address. When inheriting from standard contracts like OpenZeppelin's ERC20, utilize the functions and events they provide. For instance, the _mint and _burn internal functions already emit the standard Transfer event. This avoids redundant event emissions in your derived contract, keeping it cleaner and more gas-efficient, while still providing essential on-chain logging.
        }
        s_userLastUpdatedTimeStamp[_to] = block.timestamp;
    }

    function burn(
        address _from,
        uint256 _amount
    ) public onlyRole(MINT_AND_BURN_ROLE) {
        //A common convention in DeFi is to use type(uint256).max as an input _amount to signify an intent to interact with the user's entire balance. This helps solve the "dust" problem: tiny, fractional amounts of tokens (often from interest) that might accrue between the moment a user initiates a transaction (like a full withdrawal) and the time it's actually executed on the blockchain due to network latency or block confirmation times.
        uint256 currentTotalBalance = balanceOf(_from);

        if (_amount == type(uint256).max) {
            _amount = currentTotalBalance;
        }

        _mintAccruedInterest(_from);

        _burn(_from, _amount);
    }

    function transfer(
        address _recipients,
        uint256 _amount
    ) public override returns (bool) {
        _mintAccruedInterest(_recipients);
        _mintAccruedInterest(msg.sender);

        if (_amount == type(uint256).max) {
                                          // problem : High Rate Lock-in: A user (Wallet A) deposits a small amount into the vault when the contract's global interest rate is high. This action establishes and locks in a high personal interest rate for Wallet A. The contract is designed such that the global interest rate decreases as total deposits increase.Low Rate Deposit: At a later time, when the global interest rate has significantly decreased, the same user utilizes a different wallet (Wallet B) to deposit a very large sum of tokens. Wallet B consequently receives the current, lower interest rate.Strategic Transfer: The user then transfers the large token balance from Wallet B to Wallet A.ate Retention: Because Wallet A already possesses an established (high) interest rate, this rate is maintained. The substantial sum transferred from Wallet B now begins to accrue interest at Wallet A's original, high rate, rather than the lower rate Wallet B was assigned, or a blended average.

            _amount = balanceOf(msg.sender);
        }

        if (balanceOf(_recipients) == 0 && _amount > 0) {
            s_userInterestRate[_recipients] = s_userInterestRate[msg.sender];
        }

        bool success = super.transfer(_recipients, _amount);
        return success;
    }

    function transferFrom(
        address _sender,
        address _recipients,
        uint256 _amount
    ) public override returns (bool) {
        _mintAccruedInterest(_recipients);
        _mintAccruedInterest(_sender);

        if (_amount == type(uint256).max) {
            _amount = balanceOf(_sender);
        }

        if (balanceOf(_recipients) == 0 && _amount > 0) {
            s_userInterestRate[_recipients] = s_userInterestRate[_sender];
        }

        bool success = super.transferFrom(_sender, _recipients, _amount);
        return success;
    }

    function getPrincipleBalance() public view returns (uint256) {
        return ERC20.balanceOf(msg.sender);
    }
}
