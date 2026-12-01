@{
    RootModule        = 'TechCorp.Backup.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '3c8d1e57-6a24-4f9b-8e03-b2d7a5c4f190'
    Author            = 'TechCorp IT'
    CompanyName       = 'TechCorp (fictional)'
    Copyright         = '(c) TechCorp IT Operations Lab. MIT licence.'
    Description       = 'Hash-verified file backup engine, retention, copy, restore and recovery-objective rules for the TechCorp backup scripts (Milestone 10).'
    PowerShellVersion = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport = @(
        'New-TcBackupRepository', 'Get-TcBackupSnapshot', 'Get-TcBackupManifest', 'Compare-TcBackupManifest',
        'Get-TcSnapshotAnomaly', 'Get-TcRetentionPlan', 'ConvertFrom-TcRetention', 'Get-TcBackupJobStatus',
        'Find-TcRestorePoint', 'Measure-TcRecoveryObjective', 'Invoke-TcBackup', 'Test-TcBackupObject',
        'Test-TcBackupRepository', 'Copy-TcBackupRepository', 'Repair-TcBackupObject', 'Restore-TcBackupSnapshot',
        'Test-TcRestoredData', 'Remove-TcBackupSnapshot'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
    PrivateData       = @{ PSData = @{ Tags = @('TechCorp', 'Backup', 'Restore', 'DisasterRecovery') } }
}
