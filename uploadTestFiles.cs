// Creates test files full of random data, then uploads them to a blob container.
//
// The C# companion to createFiles.ps1 and fillBlobStorage.ps1, kept small on purpose so you can read the whole thing.
// Blobs land in storage-kit/ and are named testfile-<guid>, which means cleanUp.ps1 can find them later.
//
// Usage:
//     az login
//     dotnet run uploadTestFiles.cs -- <storageAccountName> <containerName> [fileCount]
//
// Example:
//     dotnet run uploadTestFiles.cs -- ststoragekit01 data 3
//
// Author: Shannon Eldridge-Kuehn
// Date:   2026-12-30
// Requirements:
//     - .NET 10 SDK or later
//     - Azure CLI, signed in
//     - Storage Blob Data Contributor on the storage account

#:package Azure.Identity@1.*
#:package Azure.Storage.Blobs@12.*
#:property PublishAot=false

using Azure.Identity;
using Azure.Storage.Blobs;

if (args.Length < 2)
{
    Console.Error.WriteLine("Usage: dotnet run uploadTestFiles.cs -- <storageAccountName> <containerName> [fileCount]");
    return 1;
}

string accountName = args[0];
string containerName = args[1];
int fileCount = 3;
int fileSize = 1024 * 1024;    // 1 MB

// Everything typed at the command line arrives as text, so the count has to be turned into a number.
if (args.Length > 2 && (!int.TryParse(args[2], out fileCount) || fileCount < 1))
{
    Console.Error.WriteLine($"fileCount must be a whole number of 1 or more. You gave me \"{args[2]}\".");
    return 1;
}

// The clients follow the same order as the portal: account, container, then blob.
var account = new Uri($"https://{accountName}.blob.core.windows.net");
BlobServiceClient service = new BlobServiceClient(account, new DefaultAzureCredential());
BlobContainerClient container = service.GetBlobContainerClient(containerName);

string folder = Path.Combine(Path.GetTempPath(), $"storage-kit-{Guid.NewGuid()}");
Directory.CreateDirectory(folder);

try
{
    for (int i = 1; i <= fileCount; i++)
    {
        byte[] data = new byte[fileSize];
        Random.Shared.NextBytes(data);

        string name = $"testfile-{Guid.NewGuid()}.txt";
        string path = Path.Combine(folder, name);
        File.WriteAllBytes(path, data);

        BlobClient blob = container.GetBlobClient($"storage-kit/{name}");
        await blob.UploadAsync(path, overwrite: true);
        Console.WriteLine($"{i} of {fileCount}: {blob.Name}");
    }
}
finally
{
    Directory.Delete(folder, recursive: true);    // removes the local copies, even if an upload fails
}

return 0;
