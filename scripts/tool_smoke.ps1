# 从已登录的测试账号起步。每项从用户可见入口打开，通过当前工具页面 ID 断言路由。
param(
  [string]$Target = '127.0.0.1:5555',
  [string[]]$ToolId,
  [switch]$Admin
)
$ErrorActionPreference = 'Stop'
$deveco = if ($env:DEVECO_HOME) { $env:DEVECO_HOME } else { 'C:\Program Files\Huawei\DevEco Studio' }
$hdc = Join-Path $deveco 'sdk\default\openharmony\toolchains\hdc.exe'
if ($Target -notmatch '^127\.0\.0\.1:\d+$') { throw '请选择本机模拟器的 HDC 端口。' }
$layoutPath = '/data/local/tmp/tool-smoke-' + [guid]::NewGuid().ToString('N') + '.json'
$catalog = [ordered]@{
  draw='抽签'; group='分组'; fit='体测'; hw='任务'; nt='通知'; vote='投票'; tt='课表'
  power='电费'; water='水量'; roster='名单'; roll='点名'; jw='教务'; knowledge='知识工坊'
  map='地图'; file='文件传输'; diag='诊断'
}
if ($Admin) { $catalog['stats'] = '统计' }
if (-not $ToolId) { $ToolId = @($catalog.Keys) }
foreach ($id in $ToolId) { if (-not $catalog.Contains($id)) { throw "未知或当前身份不适用的工具：$id" } }

function Invoke-Device([string]$Command) {
  $output = & $hdc -t $Target shell $Command
  if ($LASTEXITCODE -ne 0 -or ($output -match '\[Fail\]')) { throw 'HDC 模拟器操作失败。' }
  $output
}
function Read-Nodes {
  $null = Invoke-Device "uitest dumpLayout -p $layoutPath"
  $root = (Invoke-Device "cat $layoutPath") -join "`n" | ConvertFrom-Json
  $nodes = [System.Collections.Generic.Stack[object]]::new()
  $nodes.Push($root)
  while ($nodes.Count) {
    $node = $nodes.Pop()
    if ($node.attributes) { $node.attributes }
    foreach ($child in $node.children) { $nodes.Push($child) }
  }
}
function Find-Label([string]$Label) {
  Read-Nodes | Where-Object { $_.text -eq $Label -or $_.description -eq $Label } | Select-Object -First 1
}
function Click-Label([string]$Label, [switch]$Scrollable) {
  $node = Find-Label $Label
  if (-not $node -and $Scrollable) {
    foreach ($direction in @(3, 2, 2, 2, 2)) {
      $null = Invoke-Device "uitest uiInput dircFling $direction"
      Start-Sleep -Milliseconds 450
      $node = Find-Label $Label
      if ($node) { break }
    }
  }
  if (-not $node) { throw "找不到控件「$Label」。" }
  $coords = @([regex]::Matches($node.bounds, '-?\d+') | ForEach-Object { [int]$_.Value })
  if ($coords.Count -ne 4) { throw "控件「$Label」没有有效坐标。" }
  $x = [int](($coords[0] + $coords[2]) / 2)
  $y = [int](($coords[1] + $coords[3]) / 2)
  $null = Invoke-Device "uitest uiInput click $x $y"
  Start-Sleep -Milliseconds 400
}
function Assert-Page([string]$Id) {
  for ($i=0; $i -lt 6; $i++) {
    $nodes = @(Read-Nodes)
    if ($nodes.text -contains 'M2 原生实现中') { throw '进入了功能占位页。' }
    if ($nodes.id -contains "tool-page-$Id") { return }
    Start-Sleep -Milliseconds 300
  }
  throw "未进入工具 $Id。"
}

try {
  foreach ($id in $ToolId) {
    $tab = if ($id -in @('diag','stats')) { '我的' } else { '全部' }
    Click-Label $tab
    Click-Label $catalog[$id] -Scrollable
    Assert-Page $id
    if ($id -eq 'draw') {
      Click-Label '预览候选' -Scrollable
      if (-not (Find-Label '开始抽签')) { throw '候选预览未进入确认步骤。' }
      Click-Label '返回'
      if (-not (Find-Label '预览候选')) { throw '未回到抽签配置页。' }
    }
    $null = Invoke-Device 'uitest uiInput keyEvent Back'
    Start-Sleep -Milliseconds 400
    $afterBack = @(Read-Nodes)
    if ($afterBack.id -contains "tool-page-$id" -or $afterBack.text -notcontains $tab) {
      throw "离开 $id 后未返回「$tab」。"
    }
    Write-Output "PASS $id"
  }
  Write-Output "PASS $($ToolId.Count)/$($ToolId.Count)"
} finally {
  $null = & $hdc -t $Target shell "rm -f $layoutPath"
}
