// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "forge-std/Test.sol";
import "../src/UniversalSwapProxy.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

// Mock ERC20 token for testing
contract MockERC20 is ERC20 {
    constructor(string memory name, string memory symbol) ERC20(name, symbol) {
        _mint(msg.sender, 1000 * 10**18);
    }

    function mint(address to, uint256 amount) public {
        _mint(to, amount);
    }
}

// Interface for DummyRouter to access its events
interface IDummyRouter {
    event DummySwap(address from, uint256 amount, address token);
    event DummyETHSwap(address from, uint256 amount);
    
    function dummySwap(address inputToken, uint256 amount) external;
    function dummyETHSwap() external payable;
}

// DummyRouter implementation
contract DummyRouter is IDummyRouter {
    event DummySwap(address from, uint256 amount, address token);
    event DummyETHSwap(address from, uint256 amount);

    function dummySwap(address inputToken, uint256 amount) external override {
        // Transfer tokens from the caller to this contract
        if (inputToken != address(0)) {
            IERC20(inputToken).transferFrom(msg.sender, address(this), amount);
        }
        emit DummySwap(msg.sender, amount, inputToken);
    }

    function dummyETHSwap() external payable override {
        emit DummyETHSwap(msg.sender, msg.value);
    }
}

contract UniversalSwapProxyTest is Test {
    UniversalSwapProxy public proxy;
    IDummyRouter public router;
    MockERC20 public testToken;
    address public user = address(0x123);
    uint256 public constant TEST_AMOUNT = 100 * 10**18;

    // Events from DummyRouter
    event DummySwap(address from, uint256 amount, address token);
    event DummyETHSwap(address from, uint256 amount);

    function setUp() public {
        // Set up the test environment
        vm.startPrank(user);
        proxy = new UniversalSwapProxy();
        router = IDummyRouter(address(new DummyRouter()));
        testToken = new MockERC20("Test Token", "TST");
        testToken.mint(user, TEST_AMOUNT);
        vm.stopPrank();
    }

    function test_ERC20Swap() public {
        // Arrange
        uint256 amount = 100 * 10**18;
        bytes memory swapCallData = abi.encodeWithSelector(
            router.dummySwap.selector,
            address(testToken),
            amount
        );

        // Approve proxy to spend tokens
        vm.prank(user);
        testToken.approve(address(proxy), amount);

        // Act & Assert
        vm.expectEmit(true, true, true, true);
        emit DummySwap(address(proxy), amount, address(testToken));
        
        vm.prank(user);
        proxy.swap(address(router), address(testToken), amount, swapCallData);

        // Verify token balances
        assertEq(testToken.balanceOf(user), TEST_AMOUNT - amount, "User tokens not deducted");
        assertEq(testToken.balanceOf(address(router)), amount, "Router did not receive tokens");
    }

    function test_ETHSwap() public {
        // Arrange
        uint256 amount = 1 ether;
        bytes memory swapCallData = abi.encodeWithSelector(
            router.dummyETHSwap.selector
        );

        // Act & Assert
        vm.expectEmit(true, true, true, true);
        emit DummyETHSwap(address(proxy), amount);
        
        vm.deal(user, amount);
        vm.prank(user);
        proxy.swap{value: amount}(address(router), address(0), amount, swapCallData);

        // Verify ETH balances
        assertEq(address(router).balance, amount, "Router did not receive ETH");
    }

    function test_RevertWhen_InvalidRouter() public {
        // Arrange
        bytes memory swapCallData = abi.encodeWithSelector(
            router.dummySwap.selector,
            address(testToken),
            100
        );

        // Act & Assert
        vm.prank(user);
        vm.expectRevert("Router required");
        proxy.swap(address(0), address(testToken), 100, swapCallData);
    }

    function test_RevertWhen_InsufficientETH() public {
        // Arrange
        uint256 amount = 1 ether;
        bytes memory swapCallData = abi.encodeWithSelector(
            router.dummyETHSwap.selector
        );

        // Act & Assert
        vm.deal(user, amount - 1);
        vm.prank(user);
        vm.expectRevert("Incorrect ETH value sent");
        proxy.swap{value: amount - 1}(address(router), address(0), amount, swapCallData);
    }

    function test_RevertWhen_SwapFails() public {
        // Arrange
        uint256 amount = 100 * 10**18;
        bytes memory swapCallData = abi.encodeWithSignature("nonExistentFunction()");

        // Approve proxy to spend tokens
        vm.prank(user);
        testToken.approve(address(proxy), amount);

        // Act & Assert
        vm.prank(user);
        vm.expectRevert(UniversalSwapProxy.CallFailed.selector);
        proxy.swap(address(router), address(testToken), amount, swapCallData);
    }
}
