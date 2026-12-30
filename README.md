# Azure Storage Kit

**Shannon Eldridge-Kuehn · December 24, 2026**

PowerShell scripts to create Azure Storage, fill with test data, move files in, prove the copy worked, then clean up after yourself.

Most storage problems only show up when something is full, slow, or deleted. This kit gets you there on purpose, in a lab, before production does it for you. Fill a file share to 85% to see if the alert fires. Rehearse a file server migration with fake department data. Delete some blobs, then practice getting them back.

```mermaid
flowchart LR
    A[Create] --> B[Fill] --> C[Copy] --> D[Check] --> E[Protect] --> F[Clean up]
```

## Quick start: the whole kit, end to end

New here? Start at the top and keep going. You'll set up your computer, build a small lab in Azure, run the full loop from the picture above, then delete everything. Each part picks up where the last one stopped, on Windows, a Mac, or Linux.

1. [Set up your computer](#set-up-your-computer)
2. [Create your lab](#create-your-lab)
3. [Run the whole loop](#run-the-whole-loop)
4. [Delete your lab](#delete-your-lab)

Here for one specific job? [Pick a walkthrough](#pick-a-walkthrough) instead. It'll tell you if you need the lab.

**Before you start**

- **Preview first.** Scripts that change something accept `-WhatIf`.
- **Watch the cost.** Azure bills for the data you store plus the transactions to write each file. Start with a small `-targetSize`, then clean up the same day.
- **System drives are off limits.** `fillDrive.ps1` refuses the Windows system drive unless you add `-allowSystemDrive`. Filling any drive on a production server is still a bad day waiting to happen.
- **Your files are safe from cleanup.** `cleanUp.ps1` only deletes files named `testfile-<guid>`. In a container or file share, the script only looks inside the `storage-kit/` folder. Anything else stays put.

### Set up your computer

1. **Install PowerShell and Git.** On Windows, open a terminal:

   ```powershell
   winget install Microsoft.PowerShell
   winget install Git.Git
   ```

   On a Mac or Linux, follow Microsoft's guide to [installing PowerShell](https://learn.microsoft.com/powershell/scripting/install/installing-powershell). Macs offer to install Git the first time you type `git`.

2. **Open a new PowerShell window.** Type `pwsh` in any terminal. Every command below goes in this window.

3. **Install the Az module.** This takes a few minutes. Type `Y` if you're asked to trust the PowerShell Gallery.

   ```powershell
   Install-Module Az -Scope CurrentUser
   ```

   Walkthroughs 1, 2, 3, and 9 never touch Azure, which means you can skip this step for those.

4. **Download the kit.**

   ```powershell
   git clone https://github.com/sbkuehn/azureStorage.git azure-storage-kit
   cd azure-storage-kit
   ```

   No Git? Click **Code**, then **Download ZIP** at the top of this page. Unzip the file, `cd` into the folder, then run `Get-ChildItem *.ps1 | Unblock-File` on Windows.

5. **Check that scripts can run.** This only reads the help text:

   ```powershell
   Get-Help .\fillDrive.ps1
   ```

   If Windows says running scripts is disabled, run `Set-ExecutionPolicy -Scope Process RemoteSigned`, then try again.

### Create your lab

1. **Sign in.** A browser window opens.

   ```powershell
   Connect-AzAccount
   ```

2. **Pick the right subscription.** Look at the list, then switch if you need to.

   ```powershell
   Get-AzSubscription
   Set-AzContext -Subscription "<subscription name or ID>"
   ```

3. **Choose your names.** The account name has to be unique across all of Azure, using 3 to 24 lowercase letters or numbers. Change `ststoragekit01` to your own.

   ```powershell
   $rg      = "rg-storage-kit"
   $account = "ststoragekit01"
   ```

   The walkthroughs use `$rg` and `$account`. If you close PowerShell, run these two lines again.

4. **Create the storage account.** You get a container called `data`, a 100 GB file share called `files`, plus the roles to use them.

   ```powershell
   .\createStorAcct.ps1 -resourceGroup $rg -location "eastus" -storageAccountName $account `
                        -containerName "data" -shareName "files" -assignRoles
   ```

5. **Wait up to 10 minutes.** New roles aren't instant. A `403` before then usually means you're early.

Your lab is ready. Keep going to [run the whole loop](#run-the-whole-loop), or [pick a walkthrough](#pick-a-walkthrough).

### Run the whole loop

This uses about 500 MB of test data. Stay in the same PowerShell window the whole way through.

1. **Create** 20 test files on your computer.

   ```powershell
   .\createFiles.ps1 -fileNumber 20 -fileSize 1MB -filePath "$HOME/StorageTour/storage-kit"
   ```

   You should see `Files` with a count of 20.

2. **Fill** the Azure file share. Preview first, then run it for real.

   ```powershell
   .\fillAzureFiles.ps1 -resourceGroup $rg -storageAccountName $account -shareName "files" -targetSize 500MB -WhatIf
   .\fillAzureFiles.ps1 -resourceGroup $rg -storageAccountName $account -shareName "files" -targetSize 500MB
   ```

   You should see 5 files uploaded. Got a `403`? Your roles need a few more minutes.

3. **Copy** the 20 files from step 1 to the blob container.

   ```powershell
   .\uploadFilesRawAPI.ps1 -storageAccountName $account -containerName "data" -filePath "$HOME/StorageTour"
   ```

   You should see `Uploaded` with a count of 20.

4. **Check** the numbers. The `files` share should show about 0.5 GB used out of 100. The account row can stay blank for a day.

   ```powershell
   .\storageReport.ps1 -resourceGroup $rg | Format-Table
   ```

5. **Check** the contents too. Download the blobs to a second folder, then compare every file with the original.

   ```powershell
   $context = New-AzStorageContext -StorageAccountName $account -UseConnectedAccount
   New-Item -ItemType Directory -Path "$HOME/StorageTourCopy" -Force | Out-Null
   Get-AzStorageBlob -Container "data" -Prefix "storage-kit/" -Context $context |
       Get-AzStorageBlobContent -Destination "$HOME/StorageTourCopy" -Force | Out-Null

   .\compareFiles.ps1 -source "$HOME/StorageTour" -destination "$HOME/StorageTourCopy" -hash
   ```

   You want `Checked 20 files. Found 0 differences.`

6. **Protect** the account with soft delete. Give the setting a minute to take effect.

   ```powershell
   .\protectStorage.ps1 -resourceGroup $rg -storageAccountName $account -days 7
   ```

7. **Delete the blobs "by accident."** Type `Y` when asked.

   ```powershell
   .\cleanUp.ps1 -storageAccountName $account -containerName "data"
   ```

8. **Bring them back.** You should see `Found 20 deleted blobs in that date range`, then a line for each one restored.

   ```powershell
   .\retrieveSoftDeleteBlob.ps1 -storageAccountName $account -containerName "data"
   ```

9. **Clean up** your computer. Type `Y` each time you're asked.

   ```powershell
   .\cleanUp.ps1 -path "$HOME/StorageTour"
   .\cleanUp.ps1 -path "$HOME/StorageTourCopy"
   Remove-Item "$HOME/StorageTour", "$HOME/StorageTourCopy" -Recurse
   ```

That's the whole kit in one pass. Want to try something specific while you have a lab? [Pick a walkthrough](#pick-a-walkthrough), then come back to delete everything.

### Delete your lab

1. **Check what's in the resource group.** Everything on this list is about to be deleted.

   ```powershell
   Get-AzResource -ResourceGroupName $rg | Select-Object Name, ResourceType
   ```

2. **Delete the group.** Type `Y` when asked. This can't be undone.

   ```powershell
   Remove-AzResourceGroup -Name $rg
   ```

3. **Confirm the group is gone.** An error saying the group doesn't exist is the right answer here.

   ```powershell
   Get-AzResourceGroup -Name $rg
   ```

## Pick a walkthrough

Find what you want to do, then click through. Each walkthrough ends with its own cleanup. If yours needs a lab, [create one](#create-your-lab) first, then [delete the lab](#delete-your-lab) when you're done.

| I want to... | Go to | Needs a lab? | Runs on |
| --- | --- | --- | --- |
| Prove a disk alert works | [1. Test a disk alert](#1-test-a-disk-alert-on-a-windows-server) | No | Windows Server |
| Make a pile of fake files | [2. Create test files](#2-create-test-files-in-a-folder-or-server-share) | No | Anywhere |
| Test a script that deletes or archives old files | [3. Test an age-based cleanup job](#3-test-an-age-based-cleanup-job) | No | Anywhere |
| Fill a file share to a set percent | [4. Fill an Azure file share](#4-fill-an-azure-file-share) | Yes | Anywhere |
| Fill a blob container | [5. Fill a blob container](#5-fill-a-blob-container) | Yes | Anywhere |
| Get a drive letter for a file share | [6. Map a file share](#6-map-a-file-share-to-a-drive-letter) | Yes | Windows |
| Practice a file server migration | [7. Rehearse a migration](#7-rehearse-a-file-server-migration) | Yes | Windows |
| Move real files, with permissions | [8. Run the real migration](#8-run-the-real-migration) | No, uses your real share | Windows Server |
| Check a copy somebody else made | [9. Prove two folders match](#9-prove-two-folders-match) | No | Anywhere |
| Upload a folder without the Az module | [10. Upload with REST calls](#10-upload-a-folder-with-rest-calls) | Yes | Anywhere |
| Upload with C# | [11. Upload with C#](#11-create-and-upload-files-with-c) | Yes | Anywhere |
| See what's filling up | [12. Report on your storage](#12-report-on-your-storage) | No | Anywhere |
| Practice getting deleted blobs back | [13. Practice a blob recovery](#13-practice-a-blob-recovery) | Yes | Anywhere |
| Get real deleted blobs back | [14. Recover blobs after a real mistake](#14-recover-blobs-after-a-real-mistake) | No, uses your real account | Anywhere |
| Get a deleted share or container back | [15. Recover a share or container](#15-recover-a-deleted-share-or-container) | Yes | Anywhere |
| Test premium storage | [16. Use a premium account](#16-use-a-premium-account) | No, creates its own | Anywhere |
| Call any Azure REST API | [17. Call Azure with a bearer token](#17-call-azure-with-a-bearer-token) | No | Anywhere |

## Walkthroughs

### 1. Test a disk alert on a Windows Server

You'll fill a data drive past your alert threshold, watch for the alert, then undo everything.

1. **Copy three scripts to the server**, all in one folder: `createFiles.ps1`, `fillDrive.ps1`, `cleanUp.ps1`.
2. **Open PowerShell on the server**, then `cd` to that folder.
3. **Preview.** Pick a percent above your alert threshold. If the alert fires at 85, use 90.

   ```powershell
   .\fillDrive.ps1 -path D:\ -targetPercent 90 -fast -WhatIf
   ```

   You should see a line like `Write 312.4 GB of test files`. Nothing has been written yet.

4. **Fill the drive.**

   ```powershell
   .\fillDrive.ps1 -path D:\ -targetPercent 90 -fast
   ```

   The result shows how much was written, what's left, plus the new percent used:

   ```text
   Path           WrittenGB FreeGB PercentUsed
   ----           --------- ------ -----------
   D:\storage-kit     312.4     50       90.00
   ```

5. **Wait for the alert.** Most tools check on a schedule, so give yours at least one full cycle. Confirm that a person got the message, not only that a dashboard turned red.
6. **Clean up.** Type `Y` when asked.

   ```powershell
   .\cleanUp.ps1 -path D:\
   ```

7. **Check that the alert clears.** An alert that never resolves is worth finding too.

**Variations**

- **Alert based on free space?** Swap `-targetPercent 90` for `-leaveFreeGB 20`.
- **Testing backups or throughput?** Leave off `-fast`, which writes real data instead of reserving space.
- **Need to test C:?** The script refuses the system drive unless you add `-allowSystemDrive`. Please don't do this on a production server.

### 2. Create test files in a folder or server share

1. **Create the files.** This makes 100 files of 1 MB each. The folder is created for you.

   ```powershell
   .\createFiles.ps1 -fileNumber 100 -fileSize 1MB -filePath "$HOME/TestData"
   ```

2. **Look at what you made.**

   ```powershell
   Get-ChildItem "$HOME/TestData" | Select-Object -First 5
   ```

3. **Clean up.** Type `Y` when asked.

   ```powershell
   .\cleanUp.ps1 -path "$HOME/TestData"
   ```

**Variations**

- **Make a realistic department share:** mix the sizes, file types, folders, then dates.

  ```powershell
  .\createFiles.ps1 -fileNumber 500 -fileSize 10KB -maxFileSize 20MB -filePath "\\server\share\TestData" `
                    -extension .docx,.xlsx,.pdf -folders 12 -maxAgeDays 730
  ```

- **Use up space without waiting:** add `-fast` on a local NTFS drive.

The files hold random data, which means a `.docx` won't open in Word. Compression and deduplication can't shrink them either.

### 3. Test an age-based cleanup job

Use this before you trust a script or policy that deletes or archives old files on a file server.

1. **Create files with dates spread over three years.**

   ```powershell
   .\createFiles.ps1 -fileNumber 200 -fileSize 10KB -filePath "$HOME/OldFiles" -folders 5 -maxAgeDays 1095
   ```

2. **Count how many are older than your cutoff.** This example uses one year. Write the number down.

   ```powershell
   $cutoff = (Get-Date).AddDays(-365)
   (Get-ChildItem "$HOME/OldFiles" -File -Recurse | Where-Object LastWriteTime -lt $cutoff).Count
   ```

3. **Run your cleanup job** against `OldFiles`.
4. **Run step 2 again.** You want `0`.
5. **Count what's left.** Add this to your number from step 2. The total should be 200.

   ```powershell
   (Get-ChildItem "$HOME/OldFiles" -File -Recurse).Count
   ```

6. **Clean up.**

   ```powershell
   .\cleanUp.ps1 -path "$HOME/OldFiles"
   ```

**This doesn't work for blob lifecycle rules.** Azure goes by the day a blob was uploaded, not the date on your original file.

### 4. Fill an Azure file share

No mounted drive needed. This goes over port 443, which works from a Mac, a home network, or anywhere SMB is blocked. [Create your lab](#create-your-lab) first.

1. **Preview.**

   ```powershell
   .\fillAzureFiles.ps1 -resourceGroup $rg -storageAccountName $account -shareName "files" -targetSize 5GB -WhatIf
   ```

2. **Fill the share.** Only one 100 MB file ever sits on your computer. Your upload speed decides how long this takes.

   ```powershell
   .\fillAzureFiles.ps1 -resourceGroup $rg -storageAccountName $account -shareName "files" -targetSize 5GB
   ```

3. **See how full the share is.** You should see about 5 GB used out of 100.

   ```powershell
   .\storageReport.ps1 -resourceGroup $rg | Format-Table
   ```

4. **Clean up.** Type `Y` when asked.

   ```powershell
   .\cleanUp.ps1 -storageAccountName $account -shareName "files"
   ```

**Testing a quota alert?** Shrink the share first, so 85% is only 8.5 GB instead of 85 GB:

```powershell
Update-AzRmStorageShare -ResourceGroupName $rg -StorageAccountName $account -Name "files" -QuotaGiB 10
.\fillAzureFiles.ps1 -resourceGroup $rg -storageAccountName $account -shareName "files" -targetPercent 85
```

### 5. Fill a blob container

[Create your lab](#create-your-lab) first. Containers have no quota, which means nothing stops a huge `-targetSize` except you.

1. **Preview.**

   ```powershell
   .\fillBlobStorage.ps1 -storageAccountName $account -containerName "data" -targetSize 1GB -WhatIf
   ```

2. **Fill the container.** This uploads 11 blobs: 10 at 100 MB, then a smaller one to land right on 1 GB.

   ```powershell
   .\fillBlobStorage.ps1 -storageAccountName $account -containerName "data" -targetSize 1GB
   ```

3. **List what landed.**

   ```powershell
   $context = New-AzStorageContext -StorageAccountName $account -UseConnectedAccount
   Get-AzStorageBlob -Container "data" -Prefix "storage-kit/" -Context $context | Select-Object Name, Length, AccessTier
   ```

4. **Clean up.** Type `Y` when asked.

   ```powershell
   .\cleanUp.ps1 -storageAccountName $account -containerName "data"
   ```

**Variations**

- **Lots of small blobs:** add `-fileSize 1MB`.
- **A different tier:** add `-accessTier Cool` or `-accessTier Cold`. Both charge an early deletion fee when you clean up right away.

### 6. Map a file share to a drive letter

Windows only. [Create your lab](#create-your-lab) first.

1. **Use a normal PowerShell window**, not one running as administrator. Otherwise the drive won't show up in File Explorer.
2. **Map the share.** The script checks port 445 before anything else.

   ```powershell
   .\mountAzureFiles.ps1 -resourceGroup $rg -storageAccountName $account -shareName "files"
   ```

3. **Test the drive.**

   ```powershell
   "hello" | Set-Content Z:\test.txt
   Get-Content Z:\test.txt
   Remove-Item Z:\test.txt
   ```

4. **Disconnect when you're done.** The second line removes the saved storage account key.

   ```powershell
   Remove-PSDrive -Name Z
   cmdkey /delete:"$account.file.core.windows.net"
   ```

**Variations**

- **Z: is taken:** add `-driveLetter S`.
- **Port 445 is blocked:** connect to a VPN, or skip the drive letter entirely with [walkthrough 4](#4-fill-an-azure-file-share).
- **Production:** don't save the account key. Set up [identity-based access](https://learn.microsoft.com/azure/storage/files/storage-files-active-directory-overview) on the storage account, then run:

  ```powershell
  .\mountAzureFiles.ps1 -storageAccountName $account -shareName "files" -useIdentity
  ```

### 7. Rehearse a file server migration

Run this on the Windows server, or any Windows machine that can reach Azure on port 445. [Create your lab](#create-your-lab) first. You need about 2 GB free on D:, or change the path.

1. **Fake a department share.** This makes 2,000 files in 25 folders, up to three years old.

   ```powershell
   .\createFiles.ps1 -fileNumber 2000 -fileSize 10KB -maxFileSize 2MB -filePath "D:\Shares\Finance" `
                     -extension .docx,.xlsx,.pdf -folders 25 -maxAgeDays 1095
   ```

2. **Map the Azure share.**

   ```powershell
   .\mountAzureFiles.ps1 -resourceGroup $rg -storageAccountName $account -shareName "files"
   ```

3. **Preview the copy.** Robocopy lists the work in a log without copying anything.

   ```powershell
   .\copyToAzureFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance" -WhatIf
   Get-Content .\copyToAzureFiles.log -Tail 15
   ```

4. **Copy, with a timer.** The time helps you plan the real thing.

   ```powershell
   Measure-Command {
       .\copyToAzureFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance" | Out-Host
   }
   ```

   An exit code from 0 to 7 is good. The script stops with an error at 8 or higher.

5. **Prove the copy worked.** `-hash` reads every file on both sides.

   ```powershell
   .\compareFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance" -hash
   ```

   You want `Checked 2000 files. Found 0 differences.`

6. **Practice the catch-up copy.** Add a few files, then copy again. Only the new files move, which is how you keep downtime short on the real day.

   ```powershell
   .\createFiles.ps1 -fileNumber 20 -fileSize 1MB -filePath "D:\Shares\Finance"
   .\copyToAzureFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance"
   .\compareFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance" -hash
   ```

7. **Clean up both sides.** Type `Y` when asked.

   ```powershell
   .\cleanUp.ps1 -path "Z:\Finance"
   .\cleanUp.ps1 -path "D:\Shares\Finance"
   Remove-PSDrive -Name Z
   cmdkey /delete:"$account.file.core.windows.net"
   ```

### 8. Run the real migration

Rehearse with [walkthrough 7](#7-rehearse-a-file-server-migration) first. This one moves real data, keeps NTFS permissions, then switches people over. Have a backup of the source before you start.

**Before the day**

1. **Get the storage ready.** Create the account and share with a quota that fits your data. Turn on [identity-based access](https://learn.microsoft.com/azure/storage/files/storage-files-active-directory-overview), or the permissions you copy won't mean anything.
2. **Turn on protection.**

   ```powershell
   .\protectStorage.ps1 -resourceGroup "<resource group>" -storageAccountName "<account>" -days 14
   ```

3. **Open PowerShell as administrator on the file server.** Map the drive in this same window, since administrator windows can't see drives mapped in a normal one.

   ```powershell
   .\mountAzureFiles.ps1 -resourceGroup "<resource group>" -storageAccountName "<account>" -shareName "<share>"
   ```

4. **Preview, then make the first copy.** People can keep working.

   ```powershell
   .\copyToAzureFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance" -keepPermissions -WhatIf
   .\copyToAzureFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance" -keepPermissions
   ```

5. **Repeat the copy every day or so** until the switch. Each run gets shorter.

**On the day**

6. **Stop changes on the old share.** Make it read-only, or take the share offline for users.
7. **Preview the final copy.** `-mirror` deletes anything in the destination that isn't in the source. Read the log before you go further.

   ```powershell
   .\copyToAzureFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance" -keepPermissions -mirror -WhatIf
   Select-String -Path .\copyToAzureFiles.log -Pattern "EXTRA"
   ```

   Anything marked `EXTRA` will be deleted from Azure. No results means nothing gets removed.

8. **Run the final copy.** Type `Y` when asked.

   ```powershell
   .\copyToAzureFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance" -keepPermissions -mirror
   ```

9. **Prove the copy worked.** Save any problems to a file.

   ```powershell
   .\compareFiles.ps1 -source "D:\Shares\Finance" -destination "Z:\Finance" -hash |
       Export-Csv .\differences.csv -NoTypeInformation
   ```

   Don't continue until you see `Found 0 differences`. This checks contents, not permissions, which is why the next step matters.

10. **Test as a regular user.** Open a file they should reach. Then try one they shouldn't.
11. **Point people at the new share.** Keep the old one read-only for a couple of weeks before you delete anything.
12. **Remove the saved key from the server.**

    ```powershell
    Remove-PSDrive -Name Z
    cmdkey /delete:"<account>.file.core.windows.net"
    ```

### 9. Prove two folders match

Works on any two folders, no matter which tool made the copy.

1. **Start with the quick check.** This compares names plus sizes.

   ```powershell
   .\compareFiles.ps1 -source "D:\Original" -destination "E:\Copy"
   ```

2. **Then compare the contents.** This takes longer, because every file gets read on both sides. Two files can be the same size with different contents, and only this step catches them.

   ```powershell
   .\compareFiles.ps1 -source "D:\Original" -destination "E:\Copy" -hash
   ```

3. **Read the results.** Only problems are listed.

   | Status | What it means | What to do |
   | --- | --- | --- |
   | Missing from destination | The file never copied | Copy again |
   | Different size | The copy is cut short or out of date | Copy again |
   | Different contents | Same size, but the data doesn't match | Delete the bad copy, then copy again |
   | Couldn't read | The file is locked, or you don't have access | Close the file or fix the access |
   | Only in destination | The file isn't in the source | Decide if the extra file belongs there |

4. **Save the list if it's long.**

   ```powershell
   .\compareFiles.ps1 -source "D:\Original" -destination "E:\Copy" -hash | Export-Csv .\differences.csv -NoTypeInformation
   ```

### 10. Upload a folder with REST calls

Good for learning the Blob API, or for a server where you can't install the Az module. [Create your lab](#create-your-lab) first.

1. **Make a few files.** The `storage-kit` folder name lets the cleanup script find them later.

   ```powershell
   .\createFiles.ps1 -fileNumber 10 -fileSize 1MB -filePath "$HOME/RestTest/storage-kit"
   ```

2. **Upload with your own sign-in.**

   ```powershell
   .\uploadFilesRawAPI.ps1 -storageAccountName $account -containerName "data" -filePath "$HOME/RestTest"
   ```

   You should see `Uploaded` with a count of 10.

3. **Clean up.** Type `Y` each time you're asked.

   ```powershell
   .\cleanUp.ps1 -storageAccountName $account -containerName "data"
   .\cleanUp.ps1 -path "$HOME/RestTest"
   ```

**Uploading from a server without the Az module**

1. **On your own computer, create a SAS token.** This one can only add or change blobs in the `data` container. It stops working after 4 hours.

   ```powershell
   $context = New-AzStorageContext -StorageAccountName $account -UseConnectedAccount
   New-AzStorageContainerSASToken -Name "data" -Permission "cw" -ExpiryTime (Get-Date).AddHours(4) -Context $context
   ```

2. **Copy `uploadFilesRawAPI.ps1` to the server.** Then run it with the token. Read-Host keeps the token out of your command history.

   ```powershell
   $sas = Read-Host "Paste the SAS token"
   .\uploadFilesRawAPI.ps1 -storageAccountName "<account>" -containerName "data" -filePath "D:\TestData" -sasKey $sas
   ```

A SAS token is a password in URL form. Don't put one in email, chat, or a script. Files over 5,000 MB are skipped with a warning, so use [AzCopy](https://learn.microsoft.com/azure/storage/common/storage-use-azcopy-v10) for those.

### 11. Create and upload files with C#

[Create your lab](#create-your-lab) first.

1. **Install the .NET 10 SDK plus the Azure CLI.** On Windows:

   ```powershell
   winget install Microsoft.DotNet.SDK.10
   winget install Microsoft.AzureCLI
   ```

   On a Mac:

   ```bash
   brew install --cask dotnet-sdk
   brew install azure-cli
   ```

   On Linux, use Microsoft's guides for [.NET](https://learn.microsoft.com/dotnet/core/install/linux) and the [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli-linux).

2. **Open a new PowerShell window**, `cd` back to the kit, then set `$account` again.
3. **Sign in with the Azure CLI.** This is separate from `Connect-AzAccount`.

   ```powershell
   az login
   ```

4. **Run the program.** The first run takes longer while .NET downloads the Azure packages.

   ```powershell
   dotnet run uploadTestFiles.cs -- $account data 3
   ```

   You should see one line per file, ending in `3 of 3`.

5. **Clean up.** Run `Connect-AzAccount` first if you haven't in this window.

   ```powershell
   .\cleanUp.ps1 -storageAccountName $account -containerName "data"
   ```

### 12. Report on your storage

You only need Reader access. Nothing gets changed.

1. **Sign in, then pick a subscription.**

   ```powershell
   Connect-AzAccount
   Set-AzContext -Subscription "<subscription name or ID>"
   ```

2. **Run the report for the whole subscription.**

   ```powershell
   .\storageReport.ps1 | Format-Table
   ```

3. **Find the shares closest to full.**

   ```powershell
   .\storageReport.ps1 | Where-Object PercentUsed -ge 80 | Sort-Object PercentUsed -Descending | Format-Table
   ```

4. **Save a copy for Excel.**

   ```powershell
   .\storageReport.ps1 | Export-Csv .\storage.csv -NoTypeInformation
   ```

**Variations**

- **One resource group:** add `-resourceGroup "<name>"`.
- **One account:** add `-resourceGroup "<name>" -storageAccountName "<account>"`.

Account totals come from Azure Monitor, which can run a day behind. Trust the share rows right after a fill.

### 13. Practice a blob recovery

[Create your lab](#create-your-lab) first. Soft delete has to be on before anything gets deleted, which is why that step comes first.

1. **Turn on soft delete.**

   ```powershell
   .\protectStorage.ps1 -resourceGroup $rg -storageAccountName $account -days 7
   ```

2. **Upload something to lose.** This makes 10 blobs.

   ```powershell
   .\fillBlobStorage.ps1 -storageAccountName $account -containerName "data" -targetSize 50MB -fileSize 5MB
   ```

3. **Have the "accident."** Type `Y` when asked.

   ```powershell
   .\cleanUp.ps1 -storageAccountName $account -containerName "data"
   ```

4. **See what can come back.** You should see `Found 10 deleted blobs in that date range.`

   ```powershell
   .\retrieveSoftDeleteBlob.ps1 -storageAccountName $account -containerName "data" -WhatIf
   ```

5. **Bring them back.**

   ```powershell
   .\retrieveSoftDeleteBlob.ps1 -storageAccountName $account -containerName "data"
   ```

6. **Check.** You want 10.

   ```powershell
   $context = New-AzStorageContext -StorageAccountName $account -UseConnectedAccount
   @(Get-AzStorageBlob -Container "data" -Prefix "storage-kit/" -Context $context).Count
   ```

7. **Clean up for real.** Deleted blobs still cost money until the 7 days run out.

   ```powershell
   .\cleanUp.ps1 -storageAccountName $account -containerName "data"
   ```

### 14. Recover blobs after a real mistake

This only works if soft delete was on before the blobs were deleted. You need Storage Blob Data Contributor on the account.

1. **Stop whatever is deleting blobs.** Pause the script, job, or lifecycle rule first.
2. **Sign in, then pick the right subscription.**

   ```powershell
   Connect-AzAccount
   Set-AzContext -Subscription "<subscription name or ID>"
   ```

3. **Preview a tight time range.** Times are in your computer's time zone. Use `-prefix` to stick to one folder.

   ```powershell
   .\retrieveSoftDeleteBlob.ps1 -storageAccountName "<account>" -containerName "<container>" `
                                -startDate "2026-12-01 09:00" -endDate "2026-12-01 11:00" -prefix "invoices/" -WhatIf
   ```

4. **Read the list.** Too many blobs? Narrow the times. Missing some? Widen them.
5. **Restore, with a record of what came back.** Run the same command without `-WhatIf`.

   ```powershell
   .\retrieveSoftDeleteBlob.ps1 -storageAccountName "<account>" -containerName "<container>" `
                                -startDate "2026-12-01 09:00" -endDate "2026-12-01 11:00" -prefix "invoices/" |
       Export-Csv .\restored.csv -NoTypeInformation
   ```

6. **Open a few blobs** to be sure they're the ones you wanted.

**Found 0 blobs?** Check these in order:

- The default range is only the last 7 days, so older deletions need `-startDate`.
- The retention period may be over, which means the blobs are gone for good.
- The account may use blob versioning. The script skips those, so follow Microsoft's guide to [restoring a soft-deleted version](https://learn.microsoft.com/azure/storage/blobs/soft-delete-blob-manage).
- The whole container may have been deleted. Go to [walkthrough 15](#15-recover-a-deleted-share-or-container).

### 15. Recover a deleted share or container

[Create your lab](#create-your-lab) first. This one happens in the Azure portal. For a real incident, skip to step 4.

1. **Turn on soft delete.**

   ```powershell
   .\protectStorage.ps1 -resourceGroup $rg -storageAccountName $account -days 7
   ```

2. **Put a little data in the share.**

   ```powershell
   .\fillAzureFiles.ps1 -resourceGroup $rg -storageAccountName $account -shareName "files" -targetSize 50MB -fileSize 5MB
   ```

3. **Delete the whole share.** Lab only! Type `Y` when asked.

   ```powershell
   Remove-AzRmStorageShare -ResourceGroupName $rg -StorageAccountName $account -Name "files"
   ```

4. **Open the storage account in the [Azure portal](https://portal.azure.com).** Under **Data storage**, choose **File shares**, or **Containers** for a container.
5. **Turn on "Show deleted shares"**, or "Show deleted containers."
6. **Open the menu on the deleted item, then choose Undelete.** Everything inside comes back too.
7. **Check.** The share should show its data again.

   ```powershell
   .\storageReport.ps1 -resourceGroup $rg | Format-Table
   ```

8. **Clean up.**

   ```powershell
   .\cleanUp.ps1 -storageAccountName $account -shareName "files"
   ```

**Lost one file, not the whole share?** Soft delete can't help with a single file in Azure Files. You need a [share snapshot](https://learn.microsoft.com/azure/storage/files/storage-snapshots-files) or Azure Backup, set up ahead of time.

### 16. Use a premium account

Premium storage bills differently, and premium file shares charge for the size you set, not only what you use. Delete this one the same day.

1. **Sign in**, using steps 1 and 2 of [Create your lab](#create-your-lab).
2. **Create the account.** Pick one, with your own unique name.

   ```powershell
   # Premium file share
   .\createStorAcct.ps1 -resourceGroup "rg-storage-kit-premium" -location "eastus" -storageAccountName "stpremfiles01" `
                        -kind FileStorage -sku Premium_LRS -shareName "files" -shareQuotaGiB 100 -assignRoles

   # Premium blobs
   .\createStorAcct.ps1 -resourceGroup "rg-storage-kit-premium" -location "eastus" -storageAccountName "stpremblobs01" `
                        -kind BlockBlobStorage -sku Premium_LRS -containerName "data" -assignRoles
   ```

3. **Wait up to 10 minutes**, then point `$rg` and `$account` at the new account.

   ```powershell
   $rg      = "rg-storage-kit-premium"
   $account = "stpremfiles01"
   ```

4. **Run [walkthrough 4](#4-fill-an-azure-file-share) for files, or [walkthrough 5](#5-fill-a-blob-container) for blobs.** Skip `-accessTier`, since premium blobs don't have tiers.
5. **Delete the premium lab.**

   ```powershell
   Remove-AzResourceGroup -Name "rg-storage-kit-premium"
   ```

### 17. Call Azure with a bearer token

Use this when there's no cmdlet for what you need, or when you want to learn how the REST API works.

1. **Sign in.**

   ```powershell
   Connect-AzAccount
   ```

2. **Load the helper.** The first dot matters. It keeps the functions around after the script ends.

   ```powershell
   . .\bearerToken.ps1
   ```

3. **Call Azure Resource Manager.** This lists your subscriptions.

   ```powershell
   $headers = @{ Authorization = Get-AzBearerToken }
   $result = Invoke-RestMethod -Uri "https://management.azure.com/subscriptions?api-version=2022-12-01" -Headers $headers
   $result.value | Select-Object displayName, subscriptionId
   ```

4. **Call Blob Storage instead.** Storage needs its own token, plus a version header. This lists the blobs in your lab container.

   ```powershell
   $headers = @{
       Authorization  = Get-AzBearerToken -resourceUrl "https://storage.azure.com/"
       'x-ms-version' = '2023-11-03'
   }
   Invoke-RestMethod -Uri "https://$account.blob.core.windows.net/data?restype=container&comp=list" -Headers $headers
   ```

5. **Clear the token when you're done.** Anyone who has the token can act as you until it expires.

   ```powershell
   Remove-Variable headers
   ```

## All the scripts

Already know what you need? Every script on one list:

| What it does | Script | Runs on |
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
