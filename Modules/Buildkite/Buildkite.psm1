#Requires -Version 5.1
<#
.SYNOPSIS
    Buildkite CI/CD pipeline management functions.
.DESCRIPTION
    Wraps the Buildkite CLI (bk) for pipeline, build, and agent management.
    Requires the Buildkite CLI installed: https://buildkite.com/docs/agent/v3/cli-bk
#>

function Invoke-BKCommand {
    <#
    .SYNOPSIS
        Executes a Buildkite CLI (bk) command and returns stdout.
    .PARAMETER Arguments
        The argument string to pass to the bk executable.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Arguments
    )

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName             = 'bk'
    $psi.Arguments            = $Arguments
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError  = $true
    $psi.UseShellExecute      = $false

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    $proc.Start() | Out-Null

    $stdout = $proc.StandardOutput.ReadToEnd()
    $stderr = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()

    if ($proc.ExitCode -ne 0) {
        throw "bk command failed (exit $($proc.ExitCode)): $stderr"
    }

    return $stdout
}

function Get-BKPipeline {
    <#
    .SYNOPSIS
        Lists all Buildkite pipelines and optionally saves them to JSON.
    .PARAMETER OutputPath
        Path where the raw pipeline JSON will be saved. Defaults to pipelines.json in the current directory.
    #>
    [CmdletBinding()]
    param(
        [string]$OutputPath = (Join-Path -Path $PWD -ChildPath 'pipelines.json')
    )

    $raw = Invoke-BKCommand -Arguments 'pipeline list --json'
    $raw | Out-File -FilePath $OutputPath -Encoding UTF8
    $raw | ConvertFrom-Json
}

function Get-BKBuild {
    <#
    .SYNOPSIS
        Lists recent builds for a Buildkite pipeline.
    .PARAMETER Pipeline
        The pipeline slug to query.
    .PARAMETER Limit
        Maximum number of builds to return. Default: 20.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Pipeline,

        [int]$Limit = 20
    )

    $argStr = "build list --pipeline `"$Pipeline`" --limit $Limit --json"
    Invoke-BKCommand -Arguments $argStr | ConvertFrom-Json
}

function Start-BKBuild {
    <#
    .SYNOPSIS
        Triggers a new Buildkite build on the specified pipeline.
    .PARAMETER Pipeline
        The pipeline slug to build.
    .PARAMETER Branch
        The branch to build. Defaults to 'main'.
    .PARAMETER EnvVars
        Optional environment variable overrides in KEY=VALUE format.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Pipeline,

        [string]$Branch = 'main',

        [string[]]$EnvVars
    )

    $argStr = "build create --pipeline `"$Pipeline`" --branch `"$Branch`""

    if ($EnvVars) {
        foreach ($env in $EnvVars) {
            $argStr += " --env `"$env`""
        }
    }

    Invoke-BKCommand -Arguments $argStr
}

function Get-BKAgent {
    <#
    .SYNOPSIS
        Lists all registered Buildkite agents.
    #>
    [CmdletBinding()]
    param()

    Invoke-BKCommand -Arguments 'agent list --json' | ConvertFrom-Json
}

function Find-BKPipelineByRepo {
    <#
    .SYNOPSIS
        Searches a saved pipeline JSON file for pipelines matching a repository.
    .PARAMETER RepoPair
        Repository in owner/repo format, e.g. 'chef/chef'. Can include a branch suffix like 'chef/chef:main'.
    .PARAMETER PipelineJsonPath
        Path to the pipeline JSON file produced by Get-BKPipeline.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$RepoPair,

        [Parameter(Mandatory)]
        [string]$PipelineJsonPath
    )

    if (-not (Test-Path $PipelineJsonPath)) {
        throw "Pipeline JSON file not found: $PipelineJsonPath"
    }

    $json = Get-Content $PipelineJsonPath -Raw | ConvertFrom-Json

    # Handle flat array, GraphQL edges, or single object
    $pipelines = if ($json -is [System.Collections.IEnumerable] -and -not $json.edges) {
        $json
    }
    elseif ($json.edges) {
        $json.edges | ForEach-Object { $_.node }
    }
    else {
        @($json)
    }

    $target = $RepoPair.ToLower()

    foreach ($p in $pipelines) {
        if (-not $p.repository) { continue }

        $repo = $p.repository.ToLower() `
            -replace '^git@github\.com:', '' `
            -replace '^https://github\.com/', '' `
            -replace '\.git$', ''

        $name = ($p.name  ?? '').ToLower()
        $slug = ($p.slug  ?? '').ToLower()

        if ($repo -eq $target -or $name -like "*$target*" -or $slug -like "*$target*") {
            $p
        }
    }
}

Export-ModuleMember -Function @(
    'Invoke-BKCommand',
    'Get-BKPipeline',
    'Get-BKBuild',
    'Start-BKBuild',
    'Get-BKAgent',
    'Find-BKPipelineByRepo'
)
