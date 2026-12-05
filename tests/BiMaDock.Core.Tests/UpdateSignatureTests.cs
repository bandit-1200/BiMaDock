using System.Security.Cryptography;
using BiMaDock.Core.Updates;

namespace BiMaDock.Core.Tests;

public sealed class UpdateSignatureTests : IDisposable
{
    private const string Name = "BiMaDock2-Setup-2.1.0.exe";
    private readonly string _file = Path.GetTempFileName();
    private readonly ECDsa _key = ECDsa.Create(ECCurve.NamedCurves.nistP256);

    public UpdateSignatureTests() => File.WriteAllBytes(_file, [1, 2, 3, 4, 5]);

    private string PublicKey => Convert.ToBase64String(_key.ExportSubjectPublicKeyInfo());

    private string Sign(string name) =>
        Convert.ToBase64String(_key.SignData(UpdateSignature.Payload(name, SHA256.HashData(File.ReadAllBytes(_file))), HashAlgorithmName.SHA256));

    [Fact]
    public void Valid_signature_is_accepted()
    {
        Assert.True(UpdateSignature.Verify(_file, Name, Sign(Name), PublicKey));
    }

    [Fact]
    public void Changed_file_is_rejected()
    {
        string signature = Sign(Name);
        File.WriteAllBytes(_file, [1, 2, 3, 4, 6]);
        Assert.False(UpdateSignature.Verify(_file, Name, signature, PublicKey));
    }

    [Fact]
    public void Signature_of_older_version_is_rejected_for_newer_name()
    {
        Assert.False(UpdateSignature.Verify(_file, Name, Sign("BiMaDock2-Setup-2.0.0.exe"), PublicKey));
    }

    [Fact]
    public void Other_key_and_garbage_are_rejected()
    {
        Assert.False(UpdateSignature.Verify(_file, Name, Sign(Name)));
        Assert.False(UpdateSignature.Verify(_file, Name, "kein base64 !", PublicKey));
        Assert.False(UpdateSignature.Verify(_file, Name, string.Empty, PublicKey));
    }

    [Fact]
    public void Publisher_key_is_a_valid_p256_key()
    {
        using var ecdsa = ECDsa.Create();
        ecdsa.ImportSubjectPublicKeyInfo(Convert.FromBase64String(UpdateSignature.PublisherKey), out _);
        Assert.Equal(256, ecdsa.KeySize);
    }

    public void Dispose()
    {
        _key.Dispose();
        File.Delete(_file);
    }
}
