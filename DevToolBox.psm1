#Requires -Version 5.1
<#
.SYNOPSIS
    DevToolBox - A comprehensive PowerShell toolkit.
.DESCRIPTION
    Automatically imports all child modules from the Modules\ subdirectory:

      Buildkite  — Buildkite CI/CD: pipeline, build, and agent management (requires bk CLI)
      Security   — XKCD-style password generation and HMAC JWT token creation
      Utilities  — Weather lookup, URL validation, public IP, random excuse generator
      System     — Monitor details, camera/mic control, pending reboot check, disk space status
      DevTools   — GitHub REST API helpers, parallel job runner (PS7+ for parallel)

.EXAMPLE
    Import-Module DevToolBox

    # Buildkite
    Get-BKPipeline
    Get-BKBuild -Pipeline 'my-pipeline'

    # Security
    Get-SecurePassword -WordCount 3
    New-JwtToken -Issuer 'myapp' -SecretKey $env:JWT_SECRET

    # Utilities
    Get-Weather -ZipCode '94103' -Country 'us' -ApiToken $env:OWM_KEY
    Confirm-ValidUrl 'https://example.com'
    Get-PublicIPAddress

    # System
    Get-PendingReboot
    Get-DiskSpaceStatus | Where-Object Status -eq Warning
    Get-MonitorDetail

    # DevTools
    Connect-GitHub -Organization 'myorg'
    Get-GitHubRepositoryList
    1..50 | Invoke-ParallelJob -ScriptBlock { $_ * 2 }
#>

$ModuleRoot = $PSScriptRoot

# Import every child .psm1 found under Modules\
Get-ChildItem -Path (Join-Path $ModuleRoot 'Modules') -Filter '*.psm1' -Recurse |
    Sort-Object Name |
    ForEach-Object {
        Import-Module $_.FullName -Force -Global -ErrorAction Stop
    }
