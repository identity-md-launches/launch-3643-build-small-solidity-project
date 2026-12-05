// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {ERC721} from "solady/tokens/ERC721.sol";

contract MockIdentity is ERC721 {
    function mint(address to, uint256 seatId) external {
        _mint(to, seatId);
    }

    function name() public pure override returns (string memory) {
        return "Mock Seats";
    }

    function symbol() public pure override returns (string memory) {
        return "SEAT";
    }

    function tokenURI(uint256 seatId) public view override returns (string memory) {
        if (!_exists(seatId)) revert TokenDoesNotExist();
        return "";
    }
}

contract MockIMD {
    error InsufficientAllowance();
    error InsufficientBalance();

    uint8 public constant decimals = 18;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Approval(address indexed owner, address indexed spender, uint256 amount);
    event Transfer(address indexed from, address indexed to, uint256 amount);

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 approved = allowance[from][msg.sender];
        if (approved < amount) revert InsufficientAllowance();
        if (approved != type(uint256).max) allowance[from][msg.sender] = approved - amount;
        _transfer(from, to, amount);
        return true;
    }

    function _transfer(address from, address to, uint256 amount) private {
        uint256 balance = balanceOf[from];
        if (balance < amount) revert InsufficientBalance();
        balanceOf[from] = balance - amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
    }
}
