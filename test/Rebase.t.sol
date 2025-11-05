// SPDX-License-Identifier: MIT

pragma solidity ^0.8.24;

import {Test, console} from "forge-std/Test.sol";
import {RebaseToken} from "../src/RebaseToken.sol";
import {Vault} from "../src/Vault.sol";

contract RebaseTest is Test {

    RebaseToken rebaseToken;
    Vault vault;
    address OWNER = makeAddr("owner");
    address USER = makeAddr("USER");
    address SECOND_USER = makeAddr("SECOND_USER");

    function setUp() external {
        vm.startPrank(OWNER);
        rebaseToken = new RebaseToken();
        vault = new Vault(address(rebaseToken));
        rebaseToken.grantMintAndBurnRole(address(vault));
        vm.stopPrank();
    }


    function testDepositLinear(uint256 _amount) public {
        // Use more conservative bounds for testing
        _amount = bound(_amount, 1e5, type(uint96).max);    // we can also use vm.assume there we need to pass an conditon and test only allow those variable which pass that condition this test not gte that wide but bound covers edgfe casea also we jyst have to passd the limits

        console.log("Test amount: ", _amount);
        
        vm.startPrank(USER);
        vm.deal(USER, _amount);
        
        vault.deposit{value:_amount}();
        uint256 initialBalance = rebaseToken.balanceOf(USER);
        console.log("Initial balance: ", initialBalance);

        uint256 timeDelta = 1 days;
        vm.warp(block.timestamp + timeDelta);
        uint256 balanceAfterOneDay = rebaseToken.balanceOf(USER);
        console.log("Balance after one day: ", balanceAfterOneDay);
        
        uint256 differenceDayOne = balanceAfterOneDay - initialBalance;
        console.log("Difference day one: ", differenceDayOne);

        vm.warp(block.timestamp + timeDelta);
        uint256 balanceAfterTwoDays = rebaseToken.balanceOf(USER);
        console.log("Balance after two days: ", balanceAfterTwoDays);
        
        uint256 differenceDayTwo = balanceAfterTwoDays - balanceAfterOneDay;
        console.log("Difference day two: ", differenceDayTwo);

        // // Allow for a small rounding difference (1 wei) in the calculation
        // uint256 difference = differenceDayOne > differenceDayTwo ? 
        //                     differenceDayOne - differenceDayTwo : 
        //                     differenceDayTwo - differenceDayOne;
        // assert(difference <= 1);
        

        assertApproxEqAbs(differenceDayOne, differenceDayTwo, 1);   // we ise this when we know differnee is small foe exmaple hre diff is 1 which is really snall ocneidrign 1e18 is the presion thi swould hace cam while devidn gby 1e18 then roudnign of made this differnce
       
    }

    function testRedeemStraightAway(uint256 _amount) public {
        _amount = bound(_amount,1e5,type(uint96).max);
        vm.startPrank(USER);
        vm.deal(USER,_amount);
        vault.deposit{value:_amount}();
        assert(rebaseToken.balanceOf(USER)==_amount);
        vault.redeem(type(uint256).max);
        assert(rebaseToken.balanceOf(USER)==0);  //overflow means the number is bigger than uint256 if it is uint256 data type
        assert(USER.balance==_amount);   //this gives balance of address 
    }

    function testRedeemAfterSomeTime(uint256 _time, uint256 _depositAmount) public {

        // Bound deposit first so vm.deal and vault.deposit use a sane value
        _depositAmount = bound(_depositAmount, 1e5, 10e18);
        vm.startPrank(USER);
        vm.deal(USER, _depositAmount);
        // Deposit first so the user's token balance can rebase over time
        vault.deposit{value: _depositAmount}();

    // Bound time to a reasonable maximum (1 year) to avoid vm.warp overflow in fuzzed inputs
    _time = bound(_time, 1, 365 days);
        vm.warp(block.timestamp + _time);

        // Calculate reward as the excess over the original deposit (guard against underflow)
        uint256 newBalance = rebaseToken.balanceOf(USER);
        uint256 rewardAmount = newBalance > _depositAmount ? newBalance - _depositAmount : 0;

        if (rewardAmount > 0) {
            // Ensure the test actor has enough ETH to send the reward (vm.deal simulates an external reward)
            vm.deal(USER, rewardAmount);
            (bool success, ) = payable(address(vault)).call{value: rewardAmount}("");
            require(success, "reward transfer failed");
        }

        vault.redeem(type(uint256).max);

    // allow equality when there was no accrued interest
    assert(USER.balance >= _depositAmount);
        vm.stopPrank();
    }

        function testTransfer(uint256 _amount, uint256 _amountToSend) public {
            _amount = bound(_amount, 5e18, 10e18);
            vm.startPrank(USER);
            vm.deal(USER,_amount);
            vault.deposit{value:_amount}();
            
            vm.stopPrank();
            vm.startPrank(OWNER);
            rebaseToken.setInterestRate(4e10);
            vm.stopPrank();
            vm.startPrank(USER);
            _amountToSend = bound(_amountToSend,1e5,4e18);
            rebaseToken.transfer(SECOND_USER, _amountToSend);
               uint256 interestRateUser = rebaseToken.getInterestRate();
            vm.stopPrank();
            
            vm.startBroadcast(SECOND_USER);
            uint256 interestRateSecondUser = rebaseToken.getInterestRate();
            vm.stopBroadcast();

            uint256 userBalance = rebaseToken.balanceOf(USER);
            uint256 secondUserBalance = rebaseToken.balanceOf(SECOND_USER);
            assert(userBalance==_amount-_amountToSend);
            assert(secondUserBalance==_amountToSend);
            // s_userInterestRate is set to the global rate at deposit time (initially 5e10)
            assert(interestRateUser==5e10);
            assert(interestRateSecondUser==5e10);
         

        }

        function testGetPrincipleAmount(uint256 _time, uint256 _amount) public {
        _amount = bound(_amount, 5e18, 10e18);
        _time = bound(_time,1,365 days);
        vm.startPrank(USER);
        vm.deal(USER,_amount);

        vault.deposit{value:_amount}();

        vm.warp(block.timestamp + _amount);
        uint256 principalAmountAfterTime = rebaseToken.getPrincipleBalance();
        vm.stopPrank();
        assert(principalAmountAfterTime==_amount);

    }

    function testCannotSetInterestRate(uint256 _interestRate) public {
        vm.startPrank(USER);
        vm.expectRevert();
        _interestRate = bound(_interestRate, 1e1, 1e5);
        rebaseToken.setInterestRate(_interestRate);
        vm.stopPrank();
        vm.startPrank(OWNER);
        rebaseToken.setInterestRate(_interestRate);
        vm.stopPrank();
    }

    function testCanNotMintAndBurn(uint256 _amount) public {
           _amount = bound(_amount, 1e5,type(uint96).max);
        vm.startPrank(USER);
        vm.deal(USER,_amount);
     
        vm.expectRevert();
        uint256 interestRate = rebaseToken.getInterestRate();
        rebaseToken.mintToken(USER,_amount,interestRate);
        
        vault.deposit{value:_amount}();
        vm.expectRevert();
        rebaseToken.burn(USER,_amount);
        vm.stopPrank();

        vm.startPrank(address(vault));
        uint256 interestRateNow = rebaseToken.getInterestRate();
        rebaseToken.mintToken(USER,_amount,interestRateNow);
        rebaseToken.burn(USER,_amount);
        vm.stopPrank();
    }
 }
