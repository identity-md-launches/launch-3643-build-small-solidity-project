// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Ownable} from "solady/auth/Ownable.sol";
import {ERC721} from "solady/tokens/ERC721.sol";
import {Base64} from "solady/utils/Base64.sol";
import {LibString} from "solady/utils/LibString.sol";
import {MerkleProofLib} from "solady/utils/MerkleProofLib.sol";
import {SafeTransferLib} from "solady/utils/SafeTransferLib.sol";

interface ISeatIdentity {
    function ownerOf(uint256 seatId) external view returns (address);
}

interface IDelegateRegistry {
    function checkDelegateForERC721(address to, address from, address contract_, uint256 tokenId, bytes32 rights)
        external
        view
        returns (bool);
}

interface IERC5192 {
    event Locked(uint256 tokenId);
    event Unlocked(uint256 tokenId);

    function locked(uint256 tokenId) external view returns (bool);
}

contract SeatPortraits is ERC721, IERC5192, Ownable {
    error ZeroAddress();
    error InvalidPaymentRecipient();
    error ZeroArtRoot();
    error EmptyArtBase();
    error ZeroInitialPrice();
    error SeatOutOfRange();
    error NotSeatHolder();
    error NotDelegate();
    error AlreadyMinted();
    error InvalidAcknowledgement();
    error InvalidArtProof();
    error UnexpectedArtProof();
    error PriceMustDecrease();
    error Soulbound();
    error NotTokenOwner();
    error UnexpectedETH();
    error OwnershipHandoverDisabled();

    event Kept(
        uint256 indexed seatId,
        address indexed keeper,
        uint256 indexed tokenId,
        uint256 keeperIndex,
        uint256 pricePaid,
        uint256 burned
    );
    event PriceLowered(uint256 oldPrice, uint256 newPrice);
    event MintedByDelegate(uint256 indexed seatId, address indexed vault, address indexed delegate, uint256 tokenId);

    string public constant DISCLAIMER =
        "Art only. Not a seat, not from the IMD team. No rewards, no rights, no roadmap. Made for fun.";
    uint256 private constant SEAT_COUNT = 2000;
    address public constant DELEGATE_REGISTRY = 0x00000000000000447e69651d841bD8D104Bed493;

    address public immutable identity;
    address public immutable imd;
    address public immutable burnSink;
    address public immutable payee;
    bytes32 public immutable artRoot;
    string public artBase;
    string public externalBase;
    uint256 public price;
    uint256 public totalSupply;

    string private _name;
    string private _symbol;
    uint256 private _lastTokenId;

    struct Seat {
        bytes32 jpgSha256;
        bytes32 webpSha256;
        address[] keepers;
        mapping(address => uint256) keeperIndex;
    }

    mapping(uint256 => Seat) private _seats;
    mapping(uint256 => uint256) private _seatByToken;

    constructor(
        address identity_,
        address imd_,
        address burnSink_,
        address payee_,
        bytes32 artRoot_,
        string memory artBase_,
        string memory externalBase_,
        string memory name_,
        string memory symbol_,
        uint256 initialPrice_
    ) {
        if (identity_ == address(0) || imd_ == address(0) || burnSink_ == address(0) || payee_ == address(0)) {
            revert ZeroAddress();
        }
        if (burnSink_ == address(this) || payee_ == address(this)) revert InvalidPaymentRecipient();
        if (artRoot_ == bytes32(0)) revert ZeroArtRoot();
        if (bytes(artBase_).length == 0) revert EmptyArtBase();
        if (initialPrice_ == 0) revert ZeroInitialPrice();

        identity = identity_;
        imd = imd_;
        burnSink = burnSink_;
        payee = payee_;
        artRoot = artRoot_;
        artBase = artBase_;
        externalBase = externalBase_;
        _name = name_;
        _symbol = symbol_;
        price = initialPrice_;
        _initializeOwner(msg.sender);
    }

    function mint(uint256 seatId, bytes32 jpgSha256, bytes32 webpSha256, bytes32[] calldata proof, bytes32 ack)
        external
        returns (uint256 tokenId)
    {
        return _mintPortrait(msg.sender, seatId, jpgSha256, webpSha256, proof, ack, false);
    }

    function mintAsDelegate(
        address vault,
        uint256 seatId,
        bytes32 jpgSha256,
        bytes32 webpSha256,
        bytes32[] calldata proof,
        bytes32 ack
    ) external returns (uint256 tokenId) {
        return _mintPortrait(vault, seatId, jpgSha256, webpSha256, proof, ack, true);
    }

    function _mintPortrait(
        address keeper,
        uint256 seatId,
        bytes32 jpgSha256,
        bytes32 webpSha256,
        bytes32[] calldata proof,
        bytes32 ack,
        bool delegated
    ) private returns (uint256 tokenId) {
        if (seatId >= SEAT_COUNT) revert SeatOutOfRange();
        if (ack != keccak256(bytes(DISCLAIMER))) revert InvalidAcknowledgement();

        Seat storage seat = _seats[seatId];
        if (seat.keeperIndex[keeper] != 0) revert AlreadyMinted();
        _checkSeatHolder(seatId, keeper);
        if (delegated) _checkDelegate(seatId, keeper);

        // The append-only keeper history also records whether the hashes were proved.
        uint256 keeperIndex = seat.keepers.length + 1;
        if (keeperIndex == 1) {
            bytes32 leaf = keccak256(bytes.concat(keccak256(abi.encode(seatId, jpgSha256, webpSha256))));
            if (proof.length == 0 || !MerkleProofLib.verifyCalldata(proof, artRoot, leaf)) revert InvalidArtProof();
            seat.jpgSha256 = jpgSha256;
            seat.webpSha256 = webpSha256;
        } else if (jpgSha256 != bytes32(0) || webpSha256 != bytes32(0) || proof.length != 0) {
            revert UnexpectedArtProof();
        }

        uint256 pricePaid = price;
        uint256 burned = pricePaid / 2;

        seat.keepers.push(keeper);
        seat.keeperIndex[keeper] = keeperIndex;
        tokenId = ++_lastTokenId;
        ++totalSupply;
        _seatByToken[tokenId] = seatId;
        _mint(keeper, tokenId);
        emit Locked(tokenId);
        emit Kept(seatId, keeper, tokenId, keeperIndex, pricePaid, burned);
        if (delegated) emit MintedByDelegate(seatId, keeper, msg.sender, tokenId);

        SafeTransferLib.safeTransferFrom(imd, msg.sender, burnSink, burned);
        SafeTransferLib.safeTransferFrom(imd, msg.sender, payee, pricePaid - burned);
    }

    function _checkSeatHolder(uint256 seatId, address keeper) private view {
        // Normalize a reverted or malformed ownerOf response into the same gate failure.
        (bool success, bytes memory result) = identity.staticcall(abi.encodeCall(ISeatIdentity.ownerOf, (seatId)));
        if (
            !success || result.length < 32 || keeper == address(0)
                || abi.decode(result, (bytes32)) != bytes32(uint256(uint160(keeper)))
        ) {
            revert NotSeatHolder();
        }
    }

    function _checkDelegate(uint256 seatId, address vault) private view {
        (bool success, bytes memory result) = DELEGATE_REGISTRY.staticcall(
            abi.encodeCall(IDelegateRegistry.checkDelegateForERC721, (msg.sender, vault, identity, seatId, bytes32(0)))
        );
        if (!success || result.length < 32 || abi.decode(result, (uint256)) != 1) revert NotDelegate();
    }

    function lowerPrice(uint256 newPrice) external onlyOwner {
        uint256 oldPrice = price;
        if (newPrice >= oldPrice) revert PriceMustDecrease();
        price = newPrice;
        emit PriceLowered(oldPrice, newPrice);
    }

    function burn(uint256 tokenId) external {
        if (ownerOf(tokenId) != msg.sender) revert NotTokenOwner();
        delete _seatByToken[tokenId];
        --totalSupply;
        _burn(tokenId);
    }

    function isProven(uint256 seatId) public view returns (bool) {
        return _seats[seatId].keepers.length != 0;
    }

    function hashesOf(uint256 seatId) external view returns (bytes32 jpgSha256, bytes32 webpSha256) {
        Seat storage seat = _seats[seatId];
        return (seat.jpgSha256, seat.webpSha256);
    }

    function keepersOf(uint256 seatId) external view returns (address[] memory) {
        return _seats[seatId].keepers;
    }

    function keeperCount(uint256 seatId) external view returns (uint256) {
        return _seats[seatId].keepers.length;
    }

    function hasMinted(uint256 seatId, address wallet) external view returns (bool) {
        return _seats[seatId].keeperIndex[wallet] != 0;
    }

    function seatOf(uint256 tokenId) external view returns (uint256) {
        if (!_exists(tokenId)) revert TokenDoesNotExist();
        return _seatByToken[tokenId];
    }

    function keeperIndexOf(uint256 tokenId) external view returns (uint256) {
        address keeper = ownerOf(tokenId);
        return _seats[_seatByToken[tokenId]].keeperIndex[keeper];
    }

    function name() public view override returns (string memory) {
        return _name;
    }

    function symbol() public view override returns (string memory) {
        return _symbol;
    }

    function tokenURI(uint256 tokenId) public view override returns (string memory) {
        address keeper = ownerOf(tokenId);
        uint256 seatId = _seatByToken[tokenId];
        Seat storage seat = _seats[seatId];
        string memory seatNumber = LibString.toString(seatId);
        string memory keeperNumber = LibString.toString(seat.keeperIndex[keeper]);
        string memory imagePrefix = string.concat(artBase, seatNumber);

        string memory json = string.concat(
            '{"name":"Seat ',
            seatNumber,
            " portrait, keeper ",
            keeperNumber,
            '","description":"',
            DISCLAIMER,
            '","image":"',
            imagePrefix,
            ".jpg",
            '","image_small":"',
            imagePrefix,
            ".webp",
            '","image_sha256":"',
            LibString.toHexString(uint256(seat.jpgSha256), 32),
            '","image_small_sha256":"',
            LibString.toHexString(uint256(seat.webpSha256), 32),
            '","external_url":"',
            externalBase,
            seatNumber,
            '","attributes":[{"trait_type":"Seat","value":',
            seatNumber,
            '},{"trait_type":"Keeper","value":',
            keeperNumber,
            "}]}"
        );
        return string.concat("data:application/json;base64,", Base64.encode(bytes(json)));
    }

    function locked(uint256 tokenId) external view override returns (bool) {
        if (!_exists(tokenId)) revert TokenDoesNotExist();
        return true;
    }

    function supportsInterface(bytes4 interfaceId) public view override returns (bool) {
        return interfaceId == type(IERC5192).interfaceId || super.supportsInterface(interfaceId);
    }

    function transferFrom(address, address, uint256) public payable override {
        revert Soulbound();
    }

    function safeTransferFrom(address, address, uint256) public payable override {
        revert Soulbound();
    }

    function safeTransferFrom(address, address, uint256, bytes calldata) public payable override {
        revert Soulbound();
    }

    function approve(address, uint256) public payable override {
        revert Soulbound();
    }

    function setApprovalForAll(address, bool) public pure override {
        revert Soulbound();
    }

    // Solady's payable ownership methods would otherwise accept ETH.
    function transferOwnership(address newOwner) public payable override {
        if (msg.value != 0) revert UnexpectedETH();
        super.transferOwnership(newOwner);
    }

    function renounceOwnership() public payable override {
        if (msg.value != 0) revert UnexpectedETH();
        super.renounceOwnership();
    }

    function requestOwnershipHandover() public payable override {
        revert OwnershipHandoverDisabled();
    }

    function cancelOwnershipHandover() public payable override {
        revert OwnershipHandoverDisabled();
    }

    function completeOwnershipHandover(address) public payable override {
        revert OwnershipHandoverDisabled();
    }
}
