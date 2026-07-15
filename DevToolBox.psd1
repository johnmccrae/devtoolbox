@{
    RootModule        = 'DevToolBox.psm1'
    ModuleVersion     = '0.1.0'
    GUID              = '8ac10cb5-4a15-4a4e-819a-28a6b6261c78'
    Author            = 'John McCrae'
    CompanyName       = 'Chef Software'
    Copyright         = '(c) John McCrae. All rights reserved.'
    Description       = 'A comprehensive PowerShell toolkit covering Buildkite CI/CD, security utilities (password generation, JWT), system diagnostics, and developer helpers (GitHub API, parallel jobs).'
    PowerShellVersion = '5.1'

    # Child modules are loaded dynamically by DevToolBox.psm1 — no need to list them here.
    # NestedModules   = @()

    FunctionsToExport = @(
        # Buildkite
        'Invoke-BKCommand'
        'Get-BKPipeline'
        'Get-BKBuild'
        'Start-BKBuild'
        'Get-BKAgent'
        'Find-BKPipelineByRepo'

        # Security
        'Get-SecurePassword'
        'New-JwtToken'

        # Utilities
        'Get-Weather'
        'Confirm-ValidUrl'
        'Get-PublicIPAddress'
        'Get-RandomExcuse'

        # System
        'Get-MonitorDetail'
        'Get-VideoHardwareStatus'
        'Set-VideoHardware'
        'Get-PendingReboot'
        'Get-DiskSpaceStatus'

        # DevTools
        'Connect-GitHub'
        'Get-GitHubRepository'
        'Get-GitHubRepositoryList'
        'Get-GitHubFileCommitDate'
        'Invoke-ParallelJob'
    )

    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()

    PrivateData = @{
        PSData = @{
            Tags       = @('DevTools', 'Buildkite', 'GitHub', 'Security', 'Utilities', 'System')
            LicenseUri = ''
            ProjectUri = ''
            ReleaseNotes = @'
0.1.0 - Initial release.
  Buildkite : Invoke-BKCommand, Get-BKPipeline, Get-BKBuild, Start-BKBuild, Get-BKAgent, Find-BKPipelineByRepo
  Security  : Get-SecurePassword, New-JwtToken
  Utilities : Get-Weather, Confirm-ValidUrl, Get-PublicIPAddress, Get-RandomExcuse
  System    : Get-MonitorDetail, Get-VideoHardwareStatus, Set-VideoHardware, Get-PendingReboot, Get-DiskSpaceStatus
  DevTools  : Connect-GitHub, Get-GitHubRepository, Get-GitHubRepositoryList, Get-GitHubFileCommitDate, Invoke-ParallelJob
'@
        }
    }
}
