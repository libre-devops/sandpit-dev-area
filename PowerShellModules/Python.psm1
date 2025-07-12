# Create a .venv virtual environment in the current directory
function New-Venv
{
    [CmdletBinding()]
    param(
        [string]$VenvName = ".venv",
        [string]$VenvPath = $( Get-Location ).Path
    )

    $inv = $MyInvocation.MyCommand.Name

    # Determine correct Python executable
    if (Get-Command python3 -ErrorAction SilentlyContinue)
    {
        $pythonCmd = "python3"
    }
    elseif (Get-Command python -ErrorAction SilentlyContinue)
    {
        $pythonCmd = "python"
    }
    else
    {
        _LogMessage -Level ERROR -Message "Python not found" -InvocationName $inv
        return
    }

    # Get Python version
    $pythonVersion = & $pythonCmd --version
    _LogMessage -Level INFO -Message "Python version: $pythonVersion" -InvocationName $inv

    $VirtualEnvPath = Join-Path $VenvPath $VenvName

    if (Test-Path $VirtualEnvPath)
    {
        _LogMessage -Level WARN -Message "Virtual environment $VirtualEnvPath already exists." -InvocationName $inv
        return
    }

    _LogMessage -Level INFO -Message "Running: $pythonCmd -m venv $VirtualEnvPath" -InvocationName $inv
    & $pythonCmd -m venv $VirtualEnvPath
    _LogMessage -Level INFO -Message "Virtual environment '$VenvName' created at '$VirtualEnvPath'" -InvocationName $inv
}

function Initialize-Venv
{
    [CmdletBinding()]
    param(
        [string]$VenvName = '.venv',
        [string]$VenvPath = (Get-Location).Path,
        [switch]$VerifyVenv
    )

    $VirtualEnvPath = Join-Path $VenvPath $VenvName
    if (-not (Test-Path $VirtualEnvPath))
    {
        throw "No virtual environment at '$VirtualEnvPath'"
    }

    if ($IsWindows)
    {
        . (Join-Path $VirtualEnvPath 'Scripts\Activate.ps1')
    }
    else
    {
        $env:VIRTUAL_ENV = $VirtualEnvPath
        $env:PATH = "$VirtualEnvPath/bin:$env:PATH"

        # ── Save original prompt only if it exists ──────────────────────────
        $origPrompt = Get-Command prompt -ErrorAction SilentlyContinue
        if ($origPrompt -and -not (Test-Path function:\__origPrompt))
        {
            Set-Item function:\__origPrompt $origPrompt
        }

        function global:prompt
        {
            "($( Split-Path $env:VIRTUAL_ENV -Leaf )) " + (& __origPrompt)
        }
    }

    if ($VerifyVenv)
    {
        $venvPython = if ($IsWindows)
        {
            Join-Path $VirtualEnvPath 'Scripts/python.exe'
        }
        else
        {
            Join-Path $VirtualEnvPath 'bin/python'
        }
        $prefix = & $venvPython -c 'import sys, pathlib; print(pathlib.Path(sys.prefix).resolve())'
        if ($prefix -ne (Get-Item $VirtualEnvPath).FullName)
        {
            throw "Venv verification failed – expected $VirtualEnvPath, got $prefix"
        }
    }
}


function Use-Venv
{
    [CmdletBinding()]
    param(
        [string] $VenvPath = (Get-Location).Path,
        [string] $VenvName = '.venv'
    )

    $inv = $MyInvocation.MyCommand.Name
    $venvRoot = Join-Path $VenvPath $VenvName

    # region ─── CREATE IF NEEDED ──────────────────────────────────────────────
    if (-not (Test-Path $venvRoot))
    {
        _LogMessage -Level INFO -Message "Creating venv with: python -m venv $venvRoot" -InvocationName $inv
        try
        {
            python -m venv $venvRoot
        }
        catch
        {
            _LogMessage -Level ERROR -Message "Failed to create venv: $_" -InvocationName $inv
            throw
        }
    }
    # endregion

    # region ─── ACTIVATE ──────────────────────────────────────────────────────
    if ($IsWindows)
    {
        $activateScript = Join-Path $venvRoot 'Scripts\Activate.ps1'
        if (-not (Test-Path $activateScript))
        {
            _LogMessage -Level ERROR -Message "Cannot find $activateScript" -InvocationName $inv
            throw
        }
        _LogMessage -Level INFO -Message "Dot-sourcing $activateScript" -InvocationName $inv
        . $activateScript
    }
    else
    {
        # Two env-vars = “activated” for PowerShell on Linux/macOS/WSL
        _LogMessage -Level INFO -Message "Setting PATH/VIRTUAL_ENV for POSIX PowerShell" -InvocationName $inv
        $env:VIRTUAL_ENV = (Resolve-Path $venvRoot)
        $env:PATH = "$env:VIRTUAL_ENV/bin$( [IO.Path]::PathSeparator )$env:PATH"

        # Optional cosmetic prompt
        if (-not (Get-Command __origPrompt -ErrorAction SilentlyContinue))
        {
            $orig = Get-Command prompt -ErrorAction SilentlyContinue
            if ($orig)
            {
                Set-Item function:\__origPrompt $orig
            }
        }
        function global:prompt
        {
            "($( Split-Path $env:VIRTUAL_ENV -Leaf )) " + (& { & __origPrompt })
        }
    }

    _LogMessage -Level INFO -Message "Venv '$VenvName' is active." -InvocationName $inv
}

function Clear-Venv
{
    [CmdletBinding()]
    param(
        [string]$VenvName = '.venv'
    )

    $inv = $MyInvocation.MyCommand.Name
    # the path is set by Activate.ps1 on Windows and by Initialize-Venv on POSIX
    $venvRoot = if ($env:VIRTUAL_ENV)
    {
        $env:VIRTUAL_ENV
    }
    else
    {
        Join-Path (Get-Location).Path $VenvName
    }

    # Windows – deactivate function exists
    if (Get-Command -Name deactivate -CommandType Function -ErrorAction SilentlyContinue)
    {
        _LogMessage -Level INFO -Message "Running: deactivate ($venvRoot)" -InvocationName $inv
        deactivate
        _LogMessage -Level INFO -Message "Virtual environment deactivated at '$venvRoot'." -InvocationName $inv
        return
    }

    # POSIX fallback
    if ($env:VIRTUAL_ENV)
    {
        if (Test-Path function:\__origPrompt)
        {
            Set-Item function:\prompt (Get-Item function:\__origPrompt).ScriptBlock
            Remove-Item function:\__origPrompt -ErrorAction SilentlyContinue
        }

        $pathParts = $env:PATH -split [IO.Path]::PathSeparator
        $env:PATH = ($pathParts | Where-Object { $_ -ne "$venvRoot/bin" }) -join [IO.Path]::PathSeparator
        Remove-Item Env:VIRTUAL_ENV -ErrorAction SilentlyContinue

        _LogMessage -Level INFO -Message "Virtual environment deactivated at '$venvRoot'." -InvocationName $inv
    }
    else
    {
        _LogMessage -Level WARN -Message 'No virtual environment is currently active.' -InvocationName $inv
    }
}

function Remove-Venv
{
    [CmdletBinding()]
    param(
        [string]$VenvName = ".venv",
        [string]$VenvPath = $( Get-Location ).Path
    )

    $inv = $MyInvocation.MyCommand.Name
    $VirtualEnvPath = Join-Path $VenvPath $VenvName

    if (Test-Path $VirtualEnvPath)
    {
        try
        {
            _LogMessage -Level INFO -Message "Running: Remove-Item -Path $VirtualEnvPath -Recurse -Force" -InvocationName $inv
            Remove-Item -Path $VirtualEnvPath -Recurse -Force
            _LogMessage -Level INFO -Message "Virtual environment '$VenvName' fully removed from '$VirtualEnvPath'" -InvocationName $inv
        }
        catch
        {
            _LogMessage -Level ERROR -Message "Failed to remove virtual environment '$VenvName' at '$VirtualEnvPath'" -InvocationName $inv
        }
    }
    else
    {
        _LogMessage -Level ERROR -Message "Virtual environment '$VenvName' not found at '$VirtualEnvPath'" -InvocationName $inv
    }
}

function Invoke-PythonInstallRequirements
{
    [CmdletBinding()]
    param(
        [ValidateScript({ Test-Path $_ -PathType Container })]
        [string]$ProjectPath = $( Get-Location ).Path,
        [string]$RequirementsFile = 'requirements.txt',
        [switch]$Upgrade
    )

    $inv = $MyInvocation.MyCommand.Name

    # Determine correct Python executable
    if (Get-Command python3 -ErrorAction SilentlyContinue)
    {
        $pythonCmd = "python3"
    }
    elseif (Get-Command python -ErrorAction SilentlyContinue)
    {
        $pythonCmd = "python"
    }
    else
    {
        Write-Host "Error: Python not found"
        return
    }

    try
    {
        $reqPath = Join-Path $ProjectPath $RequirementsFile
        if (-not (Test-Path $reqPath))
        {
            throw "Requirements file not found: $reqPath"
        }

        $pyArgs = @('-m', 'pip', 'install', '-r', "$reqPath", '--target', "$ProjectPath/.python_packages/lib/site-packages")
        if ($Upgrade)
        {
            $pyArgs += '--upgrade'
        }

        _LogMessage -Level INFO -Message "$pythonCmd $( $pyArgs -join ' ' )" -InvocationName $inv
        & $pythonCmd @pyArgs
        if ($LASTEXITCODE)
        {
            throw "pip install failed (exit $LASTEXITCODE)."
        }

        _LogMessage -Level INFO -Message 'Dependencies installed OK.' -InvocationName $inv
    }
    catch
    {
        _LogMessage -Level ERROR -Message $_.Exception.Message -InvocationName $inv
        throw
    }
}

function Remove-PythonPackages
{
    [CmdletBinding()]
    param(
        [string]$ProjectPath = $( Get-Location ).Path
    )

    $packagesPath = Join-Path $ProjectPath ".python_packages"

    if (Test-Path $packagesPath)
    {
        try
        {
            Remove-Item -Path $packagesPath -Recurse -Force
            Write-Host "Python packages directory removed successfully."
        }
        catch
        {
            Write-Host "Error: Failed to remove the Python packages directory."
        }
    }
    else
    {
        Write-Host "Error: Python packages directory not found."
    }
}



#############################################################################
# Run pytest and optionally emit JUnit XML & coverage reports
#############################################################################
function Invoke-PytestRun
{
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({ Test-Path $_ -PathType Container })]
        [string]$ProjectPath,

        [string]$PythonExe = 'python',
        [string]$JUnitXmlPath = 'pytest-results.xml', # set '' to skip
        [string]$CoverageXmlPath = 'coverage.xml', # set '' to skip
        [string]$CoverageHtmlDir = 'htmlcov', # set '' to skip
        [string]$CliExtraArgsJson                         # JSON array
    )

    $inv = $MyInvocation.MyCommand.Name
    $orig = Get-Location
    try
    {
        Set-Location $ProjectPath

        # ── Convert extra-args JSON ⇢ array ────────────────────────────────
        $extra = @()
        if ($CliExtraArgsJson)
        {
            try
            {
                $extra = [string[]]($CliExtraArgsJson | ConvertFrom-Json)
            }
            catch
            {
                throw "CliExtraArgsJson is not valid JSON array: $( $_.Exception.Message )"
            }
        }

        # ── Assemble pytest command list ───────────────────────────────────
        $cmd = @('-m', 'pytest')

        if ($JUnitXmlPath)
        {
            $cmd += "--junitxml=$JUnitXmlPath"
        }
        if ($CoverageXmlPath)
        {
            $cmd += @('--cov', '.', "--cov-report", "xml:$CoverageXmlPath")
            if ($CoverageHtmlDir)
            {
                $cmd += "--cov-report", "html:$CoverageHtmlDir"
            }
        }
        if ($extra)
        {
            $cmd += $extra
        }

        _LogMessage -Level INFO -Message "$PythonExe $( $cmd -join ' ' )" -InvocationName $inv
        & $PythonExe @cmd
        $code = $LASTEXITCODE
        _LogMessage -Level DEBUG -Message "pytest exit-code: $code" -InvocationName $inv

        if ($code)
        {
            throw "pytest failed (exit $code)."
        }

        _LogMessage -Level INFO -Message 'pytest completed successfully.' -InvocationName $inv
    }
    catch
    {
        _LogMessage -Level ERROR -Message $_.Exception.Message -InvocationName $inv
        throw
    }
    finally
    {
        Set-Location $orig
    }
}

function Invoke-UvInstall
{
    [CmdletBinding()]
    param(
        [switch]$Force,
        [switch]$UsePipx = $false,
        [switch]$Global
    )

    $inv = $MyInvocation.MyCommand.Name

    $uvCmd = Get-Command uv -ErrorAction SilentlyContinue

    # ── Early‑exit if present and not forced ────────────────────────────────
    if ($uvCmd)
    {
        if (-not $Force)
        {
            _LogMessage -Level INFO -Message "uv already installed ($( $uvCmd.Source ))" -InvocationName $inv
            return
        }
    }

    # ── Preferred path: pipx ───────────────────────────────────────────────
    if ($UsePipx -and (Get-Command pipx -ErrorAction SilentlyContinue))
    {
        $cmd = @('pipx', 'install', '--force', 'uv')
        if ($Global)
        {
            $cmd += '--system-site-packages'
        }
        _LogMessage -Level INFO -Message "$( $cmd -join ' ' )" -InvocationName $inv
        & $cmd
    }
    else
    {
        # ── Fallback: Astral install script (PowerShell on Windows, shell elsewhere) ──
        $scriptCmd = @('pwsh', '-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', 'irm https://astral.sh/uv/install.ps1 | iex')
        _LogMessage -Level INFO -Message "$( $scriptCmd -join ' ' )" -InvocationName $inv
        & $scriptCmd
    }

    if ($LASTEXITCODE)
    {
        throw "uv installation failed (exit $LASTEXITCODE)."
    }
    _LogMessage -Level INFO -Message 'uv installation complete.' -InvocationName $inv
}

function Invoke-UvNewVenv
{
    [CmdletBinding()]
    param(
        [string]$VenvName = '.venv',
        [string]$VenvPath = (Get-Location).Path,
        [string]$PythonVersion,
        [switch]$Force
    )

    $inv = $MyInvocation.MyCommand.Name

    if (-not (Get-Command uv -ErrorAction SilentlyContinue))
    {
        throw 'uv is not installed – run Invoke-InstallUv first.'
    }

    $venvRoot = Join-Path $VenvPath $VenvName

    if (Test-Path $venvRoot)
    {
        if (-not $Force)
        {
            _LogMessage -Level WARN -Message "Virtual env $venvRoot already exists – use -Force to recreate." -InvocationName $inv
            return
        }
        _LogMessage -Level INFO -Message "Removing existing venv $venvRoot" -InvocationName $inv
        Remove-Item -Path $venvRoot -Recurse -Force
    }

    $args = @('venv', $venvRoot)
    if ($PythonVersion)
    {
        $args += '--python'; $args += $PythonVersion
    }

    _LogMessage -Level INFO -Message "uv $( $args -join ' ' )" -InvocationName $inv
    & uv @args
    if ($LASTEXITCODE)
    {
        throw "uv venv failed (exit $LASTEXITCODE)."
    }

    _LogMessage -Level INFO -Message "Virtual environment created at $venvRoot" -InvocationName $inv
}

function Invoke-UvPythonInstall
{
    [CmdletBinding()]
    param(
        [string[]]$PythonVersion = @()
    )

    $inv = $MyInvocation.MyCommand.Name
    if (-not (Get-Command uv -ErrorAction SilentlyContinue))
    {
        throw 'uv is not installed – run Invoke-InstallUv first.'
    }

    $args = @('python', 'install', '--preview')
    if ($Version)
    {
        $args += $PythonVersion
    }

    _LogMessage -Level INFO -Message "uv $( $args -join ' ' )" -InvocationName $inv
    & uv @args
    if ($LASTEXITCODE)
    {
        throw "uv python install failed (exit $LASTEXITCODE)."
    }

    if ($Version)
    {
        _LogMessage -Level INFO -Message "Python $( $Version -join ', ' ) installed." -InvocationName $inv
    }
    else
    {
        _LogMessage -Level INFO -Message 'Latest Python installed.' -InvocationName $inv
    }
}

function Invoke-UvPipInstall
{
    [CmdletBinding()]
    param(
        [ValidateScript({ Test-Path $_ })]
        [string]$RequirementsFile = 'requirements.txt',
        [switch]$Upgrade,
        [string[]]$ExtraArgs
    )

    $inv = $MyInvocation.MyCommand.Name
    if (-not (Get-Command uv -ErrorAction SilentlyContinue))
    {
        throw 'uv is not installed – run Invoke-InstallUv first.'
    }

    $args = @('pip', 'install', '-r', $RequirementsFile)
    if ($Upgrade)
    {
        $args += '--upgrade'
    }
    if ($ExtraArgs)
    {
        $args += $ExtraArgs
    }

    _LogMessage -Level INFO -Message "uv $( $args -join ' ' )" -InvocationName $inv
    & uv @args
    if ($LASTEXITCODE)
    {
        throw "uv pip install failed (exit $LASTEXITCODE)."
    }

    _LogMessage -Level INFO -Message "Dependencies from $RequirementsFile installed." -InvocationName $inv
}


function Invoke-UvVenvRemove
{
    [CmdletBinding()]
    param(
        [string]$VenvName = '.venv',
        [string]$VenvPath = (Get-Location).Path,
        [switch]$Quiet
    )

    $inv = $MyInvocation.MyCommand.Name
    $venvRoot = Join-Path $VenvPath $VenvName

    if (-not (Get-Command uv -ErrorAction SilentlyContinue))
    {
        throw 'uv is not installed – run Invoke-InstallUv first.'
    }

    if (Test-Path $venvRoot)
    {
        if (-not $Quiet)
        {
            _LogMessage -Level INFO -Message "Removing venv $venvRoot" -InvocationName $inv
        }
        Remove-Item -Recurse -Force -Path $venvRoot
        if (-not $Quiet)
        {
            _LogMessage -Level INFO -Message "Virtual environment deleted." -InvocationName $inv
        }
    }
    else
    {
        _LogMessage -Level WARN -Message "No venv found at $venvRoot" -InvocationName $inv
    }
}

function Invoke-UvVenvActivate
{
    [CmdletBinding()]
    param(
        [string]$VenvName = '.venv',
        [string]$VenvPath = (Get-Location).Path,
        [switch]$CreateIfMissing,
        [switch]$VerifyVenv
    )

    $inv = $MyInvocation.MyCommand.Name
    $venvRoot = Join-Path $VenvPath $VenvName

    if (-not (Test-Path $venvRoot))
    {
        if ($CreateIfMissing)
        {
            _LogMessage -Level INFO -Message "No venv found; creating with uv…" -InvocationName $inv
            Invoke-UvNewVenv -VenvName $VenvName -VenvPath $VenvPath
        }
        else
        {
            throw "No virtual environment at '$venvRoot'. Use -CreateIfMissing to build one."
        }
    }

    Initialize-Venv -VenvName $VenvName -VenvPath $VenvPath -VerifyVenv:$VerifyVenv.IsPresent
    _LogMessage -Level INFO -Message "Venv activated at '$venvRoot'." -InvocationName $inv
}

function Invoke-UvVenvClear
{
    [CmdletBinding()]
    param(
        [string]$VenvName = '.venv',
        [string]$VenvPath = (Get-Location).Path
    )

    $inv = $MyInvocation.MyCommand.Name
    $venvRoot = Join-Path $VenvPath $VenvName

    Clear-Venv -VenvName $VenvName
    _LogMessage -Level INFO -Message "Venv deactivated at '$venvRoot'." -InvocationName $inv
}


#############################################################################
# Export public symbols
#############################################################################
Export-ModuleMember -Function `
          New-Venv, `
              Initialize-Venv, `
              Clear-Venv, `
              Use-Venv, `
              Remove-Venv, `
              Invoke-PythonInstallRequirements, `
              Remove-PythonPackages, `
              Invoke-PytestRun, `
              Invoke-UvInstall, `
              Invoke-UvNewVenv, `
              Invoke-UvPythonInstall, `
              Invoke-UvPipInstall, `
              Invoke-UvVenvRemove, `
              Invoke-UvVenvActivate, `
              Invoke-UvVenvClear
