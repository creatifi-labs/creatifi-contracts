// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title IXellarVerifier
/// @notice Antarmuka registry/attestor on-chain milik/terkait Xellar
///         yang menandakan alamat telah lulus verifikasi KYC/identitas.
/// @dev    Implementasi konkret disediakan pihak Xellar / integrator lokal.
interface IXellarVerifier {
    /// @notice Mengembalikan true jika wallet telah terverifikasi.
    function isVerified(address user) external view returns (bool);
}
