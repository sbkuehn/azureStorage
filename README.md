# Azure Storage Kit

**Shannon Eldridge-Kuehn · December 24, 2026**

PowerShell scripts to create Azure Storage, fill with test data, move files in, prove the copy worked, then clean up after yourself.

Most storage problems only show up when something is full, slow, or deleted. This kit gets you there on purpose, in a lab, before production does it for you. Fill a file share to 85% to see if the alert fires. Rehearse a file server migration with fake department data. Delete some blobs, then practice getting them back.

```mermaid
flowchart LR
    A[Create] --> B[Fill] --> C[Copy] --> D[Check] --> E[Protect] --> F[Clean up]
```

## Quick start

You'll need [PowerShell](https://learn.microsoft.com/powershell/scripting/install/installing-powershell) 5.1 or later, a current [Az module](https://learn.microsoft.com/powershell/azure/install-azure-powershell) (Az.Storage 8.0 or newer), plus an Azure subscription where you're an Owner. Storage account names have to be unique across all of Azure, so replace `ststoragekit01` with your own everywhere below.

```powershell
git clone https://github.com/sbkuehn/azureStorage.git azure-storage-kit
cd azure-storage-kit
Connect-AzAccount

# 1. Create a storage account with a container and a 100 GB file share
.\createStorAcct.ps1 -resourceGroup "rg-storage-kit" -location "eastus" -storageAccountName "ststoragekit01" `
                     -containerName "data" -shareName "files" -assignRoles

# 2. Add 5 GB of test files to the share (give the new roles up to 10 minutes first)
.\fillAzureFiles.ps1 -resourceGroup "rg-storage-kit" -storageAccountName "ststoragekit01" -shareName "files" -targetSize 5GB

# 3. See how full the share is
.\storageReport.ps1 -resourceGroup "rg-storage-kit" | Format-Table

# 4. Delete the test files
.\cleanUp.ps1 -storageAccountName "ststoragekit01" -shareName "files"
```

Done with the lab? `Remove-AzResourceGroup -Name "rg-storage-kit"` deletes everything in that resource group.

## Pick your script

| I want to... | Script | Runs on |
| --- | --- | --- |
| **Create** | | |
| Create a storage account, container, or file share | [`createStorAcct.ps1`](createStorAcct.ps1) | Anywhere |
| Create test files in a folder or server share | [`createFiles.ps1`](createFiles.ps1) | Anywhere |
| **Fill** | | |
| Fill a Windows Server drive to a set percent | [`fillDrive.ps1`](fillDrive.ps1) | The server |
| Fill an Azure file share without mounting a drive | [`fillAzureFiles.ps1`](fillAzureFiles.ps1) | Anywhere |
| Fill a blob container | [`fillBlobStorage.ps1`](fillBlobStorage.ps1) | Anywhere |
| **Copy** | | |
| Map a file share to a drive letter | [`mountAzureFiles.ps1`](mountAzureFiles.ps1) | Windows |
| Copy a server folder to Azure Files | [`copyToAzureFiles.ps1`](copyToAzureFiles.ps1) | Windows |
| Upload a folder to Blob Storage with raw REST calls | [`uploadFilesRawAPI.ps1`](uploadFilesRawAPI.ps1) | Anywhere |
| Create and upload test files with C# (needs the [.NET 10 SDK](https://dotnet.microsoft.com/download)) | [`uploadTestFiles.cs`](uploadTestFiles.cs) | Anywhere |
| **Check** | | |
| Prove two folders match after a copy | [`compareFiles.ps1`](compareFiles.ps1) | Anywhere |
| See how full accounts and shares are | [`storageReport.ps1`](storageReport.ps1) | Anywhere |
| **Protect** | | |
| Turn on soft delete | [`protectStorage.ps1`](protectStorage.ps1) | Anywhere |
| Restore deleted blobs from a date range | [`retrieveSoftDeleteBlob.ps1`](retrieveSoftDeleteBlob.ps1) | Anywhere |
| **Clean up** | | |
| Delete the test files this kit made | [`cleanUp.ps1`](cleanUp.ps1) | Anywhere |
| **Helper** | | |
| Get a bearer token for any Azure REST call | [`bearerToken.ps1`](bearerToken.ps1) | Anywhere |

"Anywhere" means Windows, macOS, or Linux. Keep the scripts together in one folder, since a few of them call each other.

Every script explains itself:

```powershell
Get-Help .\fillDrive.ps1 -Full
```

## Recipes

The last two recipes pick up from the storage account you created in the quick start.

### Test a disk alert on a Windows Server

Copy `createFiles.ps1`, `fillDrive.ps1`, and `cleanUp.ps1` to the server, then run:

```powershell
.\fillDrive.ps1 -path D:\ -targetPercent 90 -fast -WhatIf   # preview
.\fillDrive.ps1 -path D:\ -targetPercent 90 -fast           # fill
.\cleanUp.ps1 -path D:\                                     # undo
```

`-fast` reserves space without writing data, which takes seconds on an NTFS drive. Leave that switch off to test throughput or backups.

### Rehearse a file server migration

Run this one on the Windows server, or any Windows machine that can reach Azure on port 445.

```powershell
# Fake a department share: 2,000 files, about 2 GB total, up to three years old
.\createFiles.ps1 -fileNumber 2000 -fileSize 10KB -maxFileSize 2MB -filePath "D:\Shares\Finance" `
                  -extension .docx,.xlsx,.pdf -folders 25 -maxAgeDays 1095

# Mount, copy, prove
.\mountAzureFiles.ps1 -resourceGroup "rg-storage-kit" -storageAccountName "ststoragekit01" -shareName "files"
.\copyToAzureFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance"
.\compareFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance" -hash
```

### Practice a blob recovery

Soft delete has to be on before anything gets deleted, which is why that step comes first.

```powershell
.\protectStorage.ps1 -resourceGroup "rg-storage-kit" -storageAccountName "ststoragekit01" -days 7
.\fillBlobStorage.ps1 -storageAccountName "ststoragekit01" -containerName "data" -targetSize 50MB -fileSize 5MB
.\cleanUp.ps1 -storageAccountName "ststoragekit01" -containerName "data"                  # the "accident"
.\retrieveSoftDeleteBlob.ps1 -storageAccountName "ststoragekit01" -containerName "data"   # the save
```

## Before you fill anything

- **Preview first.** Scripts that change something accept `-WhatIf`.
- **Watch the cost.** Azure bills for the data you store plus the transactions to write each file. Start with a small `-targetSize`, then clean up the same day.
- **System drives are off limits.** `fillDrive.ps1` refuses the Windows system drive unless you add `-allowSystemDrive`. Filling any drive on a production server is still a bad day waiting to happen.
- **Your files are safe from cleanup.** `cleanUp.ps1` only deletes files named `testfile-<guid>`. In a container or file share, the script only looks inside the `storage-kit/` folder. Anything else stays put.

## Permissions

The fill, cleanup, and restore scripts use your Entra ID sign-in instead of storage account keys. Being an Owner lets you manage a storage account, but reading or writing the data inside takes a separate data role. `createStorAcct.ps1 -assignRoles` gives you the blob role plus the file share role.

| To do this | You need |
| --- | --- |
| Create accounts, turn on soft delete, mount with a key | Contributor |
| Give yourself the data roles with `-assignRoles` | Owner or User Access Administrator |
| Fill or clean a file share | Storage File Data Privileged Contributor, plus Reader |
| Fill, clean, upload to, or restore a container | Storage Blob Data Contributor |
| Run the report | Reader |

## When something breaks

| What you see | What to try |
| --- | --- |
| `403` or "not authorized" right after setup | Wait 10 minutes for the roles to kick in. Still stuck? Check the storage account's firewall. |
| Can't reach port 445 | Many internet providers block SMB. Use a VPN or `fillAzureFiles.ps1`, which goes over port 443. |
| "Running scripts is disabled" | Run `Set-ExecutionPolicy -Scope Process RemoteSigned`, then `Unblock-File *.ps1` if you downloaded a zip. |
| The account row is blank or shows 0 GB after a fill | Azure Monitor can take a day to catch up. The share rows in the report are current. |

## License

MIT. See [LICENSE](LICENSE). Four scripts also carry their original Microsoft sample code notice: `bearerToken.ps1`, `createFiles.ps1`, `createStorAcct.ps1`, and `uploadFilesRawAPI.ps1`.
