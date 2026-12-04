# 鸿蒙工程构建脚本（等价于 DevEco 的 assembleHap，不需要打开 IDE）
#
# 用法：
#   .\scripts\build.ps1                 # 默认 assembleHap（未签名）
#   .\scripts\build.ps1 -Task clean     # 清理
#   .\scripts\build.ps1 -Signed         # 需要 DevEco 已配置自动签名（build-profile.json5 里有 signingConfigs）
#   .\scripts\build.ps1 -VerifyApp 路径.app  # 只读核验既有 APP 整包签名
[CmdletBinding(DefaultParameterSetName = 'Build')]
param(
    [Parameter(ParameterSetName = 'Build')]
    [string]$Task = 'assembleHap',
    [Parameter(ParameterSetName = 'Build')]
    [switch]$Signed,
    [Parameter(Mandatory, ParameterSetName = 'Verify')]
    [string]$VerifyApp
)
$ErrorActionPreference = 'Stop'

$deveco = if ($env:DEVECO_HOME) { $env:DEVECO_HOME } else { 'C:\Program Files\Huawei\DevEco Studio' }
if (-not (Test-Path $deveco)) {
    throw "未找到 DevEco Studio：$deveco（可用环境变量 DEVECO_HOME 指定安装目录）"
}
if ($PSCmdlet.ParameterSetName -eq 'Verify') {
    $package = Get-Item -LiteralPath $VerifyApp
    if ($package.PSIsContainer -or $package.Extension -ne '.app') { throw '请选择需要核验的 APP 文件。' }
    $java = Join-Path $deveco 'jbr\bin\java.exe'
    $tool = Join-Path $deveco 'sdk\default\openharmony\toolchains\lib\hap-sign-tool.jar'
    $directory = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))))
    $chain = Join-Path $directory.FullName 'chain.cer'
    $provision = Join-Path $directory.FullName 'profile.p7b'
    try {
        & $java -jar $tool verify-app -inFile $package.FullName -outCertChain $chain -outProfile $provision
        if ($LASTEXITCODE -ne 0 -or (Get-Item -LiteralPath $chain).Length -eq 0 -or (Get-Item -LiteralPath $provision).Length -eq 0) {
            throw 'APP 整包签名核验失败。'
        }
        Get-FileHash -Algorithm SHA256 -LiteralPath $package.FullName
    } finally {
        foreach ($file in $chain, $provision) {
            if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
        }
        $directory.Delete()
    }
    return
}
$env:DEVECO_SDK_HOME = Join-Path $deveco 'sdk'
$hvigorw = Join-Path $deveco 'tools\hvigor\bin\hvigorw.bat'
$projectRoot = Split-Path -Parent $PSScriptRoot

Push-Location $projectRoot
try {
    $args = @('--mode', 'module', '-p', 'product=default', $Task, '--no-daemon')
    if ($Signed) {
        $args = @('--mode', 'project', '-p', 'product=default', $Task, '--no-daemon')
    }
    & $hvigorw @args
    if ($LASTEXITCODE -ne 0) {
        throw "构建失败（exit $LASTEXITCODE）"
    }
    Get-ChildItem 'entry\build\default\outputs\default' -Filter *.hap -ErrorAction SilentlyContinue |
        ForEach-Object { Write-Host ("HAP: {0}  {1} B" -f $_.Name, $_.Length) -ForegroundColor Green }
} finally {
    Pop-Location
}
