// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity ^0.8.0;

import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { SafeERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

contract UniversalSwapProxy {
    using SafeERC20 for IERC20;

    error CallFailed();

    event SwapExecuted(address indexed user, address indexed router);

    function swap(
        address router,
        bytes calldata swapCallData
    ) external payable returns (bytes memory result) {
        require(router != address(0), "Router required");

        (bool success, bytes memory ret) = router.call{value: msg.value}(swapCallData);
        if (!success) revert CallFailed();

        emit SwapExecuted(msg.sender, router);

        return ret;
    }

    receive() external payable {}
}
