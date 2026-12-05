using System.Security.Cryptography;
using System.Text;

namespace BiMaDock.Core.Updates;

/// <summary>
/// Prüft, ob ein heruntergeladener Installer vom Herausgeber signiert ist (ECDSA P-256 mit SHA-256).
/// Den privaten Schlüssel hat nur der Herausgeber (siehe tools/new-signing-key.ps1 und tools/sign-release.ps1),
/// ein gekaperter GitHub-Account reicht deshalb nicht, um allen Docks ein fremdes Programm unterzuschieben.
/// </summary>
public static class UpdateSignature
{
    /// <summary>Öffentlicher Schlüssel des Herausgebers (SubjectPublicKeyInfo, Base64).</summary>
    public const string PublisherKey =
        "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEZO0LvULCRZPT7gmr4zgCdzY4EbvHUTZaLKJ2DemANqBwFmvzrUWHMDyN7fWtRnHC/LCbpEBTK3vpS3oTxm4nKQ==";

    /// <summary>Endung der Signaturdatei, die neben dem Installer im Release liegt.</summary>
    public const string Extension = ".sig";

    /// <summary>
    /// Signierter Text: Dateiname und SHA-256 der Datei. Der Name enthält die Version,
    /// so lässt sich ein alter, echt signierter Installer nicht als neue Version ausgeben.
    /// </summary>
    public static byte[] Payload(string assetName, byte[] sha256) =>
        Encoding.UTF8.GetBytes($"{assetName}\n{Convert.ToHexString(sha256)}");

    /// <summary>True, wenn <paramref name="signatureBase64"/> zu Datei und Name passt.</summary>
    public static bool Verify(string file, string assetName, string signatureBase64, string publicKey = PublisherKey)
    {
        if (!TryDecode(signatureBase64, out byte[] signature))
        {
            return false;
        }

        byte[] hash;
        using (var stream = File.OpenRead(file))
        {
            hash = SHA256.HashData(stream);
        }

        using var ecdsa = ECDsa.Create();
        ecdsa.ImportSubjectPublicKeyInfo(Convert.FromBase64String(publicKey), out _);
        return ecdsa.VerifyData(Payload(assetName, hash), signature, HashAlgorithmName.SHA256);
    }

    private static bool TryDecode(string text, out byte[] bytes)
    {
        bytes = new byte[96];
        return Convert.TryFromBase64String((text ?? string.Empty).Trim(), bytes, out int written)
            && (bytes = bytes[..written]).Length > 0;
    }
}
