param (
    [string]$PythonVersion = "3.9"
)

$ErrorActionPreference = 'Stop'
$currentWorkingDirectory = (Get-Location).path


# Get script directory
$scriptDir = Split-Path -Path $MyInvocation.MyCommand.Definition -Parent

# Import all required modules
$modules = @("Logger", "Utils", "Python")
$modulesFolder = "PowerShellModules"
foreach ($module in $modules)
{
    $modulePath = Join-Path -Path $scriptDir -ChildPath "$modulesFolder/$module.psm1"
    if (Test-Path $modulePath)
    {
        Import-Module $modulePath -Force -ErrorAction Stop
    }
    else
    {
        Write-Host "ERROR:  [$( $MyInvocation.MyCommand.Name )] Module not found: $modulePath" -ForegroundColor Red
        exit 1
    }
}

try
{
    Invoke-UvInstall
    Invoke-UvPythonInstall -PythonVersion @($PythonVersion)
    Invoke-UvNewVenv -PythonVersion $PythonVersion
    Invoke-UvVenvActivate
    Invoke-UvPipInstall
}
catch
{
    _LogMessage -Level "ERROR" -Message "Error: $( $_.Exception.Message )" -InvocationName "$( $MyInvocation.MyCommand.Name )"
    exit 1
}
finally
{
    Invoke-UvVenvClear
    Invoke-UvVenvRemove
    Set-Location $currentWorkingDirectory
}