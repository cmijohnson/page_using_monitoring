# get_server_info.ps1
# 收集Windows服务器实时信息并输出为JSON

# 禁用PowerShell的进度条和警告，确保输出干净的JSON
$ProgressPreference = 'SilentlyContinue'
$WarningPreference = 'SilentlyContinue'

$info = @{}

try {
    # 操作系统信息
    $os = Get-CimInstance Win32_OperatingSystem
    $info.OS = $os.Caption
    $info.Uptime = (Get-Date) - $os.LastBootUpTime | Select-Object -ExpandProperty TotalDays | ForEach-Object { "{0:N2} 天" -f $_ }

    # CPU 使用率
    $cpuCounter = Get-Counter '\Processor(_Total)\% Processor Time' -ErrorAction SilentlyContinue
    if ($cpuCounter) {
        $info.CPUUsage = $cpuCounter.CounterSamples.CookedValue | ForEach-Object { "{0:N2}%" -f $_ }
    } else {
        $info.CPUUsage = "N/A"
    }

    # 内存信息
    $totalMemoryBytes = (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory
    $availableMemoryMBytes = (Get-Counter '\Memory\Available MBytes').CounterSamples.CookedValue
    $totalMemoryGB = $totalMemoryBytes / 1GB
    $availableMemoryGB = $availableMemoryMBytes / 1024
    $usedMemoryGB = $totalMemoryGB - $availableMemoryGB
    $info.MemoryTotal = "{0:N2} GB" -f $totalMemoryGB
    $info.MemoryUsed = "{0:N2} GB" -f $usedMemoryGB
    $info.MemoryAvailable = "{0:N2} GB" -f $availableMemoryGB
    $info.MemoryUsagePercent = "{0:N2}%" -f (($usedMemoryGB / $totalMemoryGB) * 100)

    # 磁盘信息 (C: 盘为例，可扩展)
    $diskC = Get-WmiObject Win32_LogicalDisk -Filter "DeviceID='C:'" -ErrorAction SilentlyContinue
    if ($diskC) {
        $totalSpaceGB = $diskC.Size / 1GB
        $freeSpaceGB = $diskC.FreeSpace / 1GB
        $usedSpaceGB = $totalSpaceGB - $freeSpaceGB
        $info.DiskC = @{
            Total = "{0:N2} GB" -f $totalSpaceGB
            Used = "{0:N2} GB" -f $usedSpaceGB
            Free = "{0:N2} GB" -f $freeSpaceGB
            UsagePercent = "{0:N2}%" -f (($usedSpaceGB / $totalSpaceGB) * 100)
        }
    } else {
        $info.DiskC = @{
            Total = "N/A"; Used = "N/A"; Free = "N/A"; UsagePercent = "N/A"
        }
    }

    # IP 地址 (获取主要IPv4地址)
    $primaryIP = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object {$_.InterfaceAlias -like "*Ethernet*" -and $_.PrefixLength -lt 32 -and $_.IPAddress -notlike "169.254.*"}).IPAddress | Select-Object -First 1
    $info.IPAddress = $primaryIP

    # 占用 CPU 最高的进程 (Top 5)
    $processes = Get-Process | Sort-Object CPU -Descending | Select-Object -First 5 ProcessName, Id, @{Name='CPU(s)'; Expression={"{0:N2}" -f $_.CPU}}, @{Name='WorkingSet(MB)'; Expression={"{0:N2}" -f ($_.WS / 1MB)}}
    $info.TopProcesses = $processes

    # 将所有信息转换为JSON格式输出
    $info | ConvertTo-Json -Depth 5 -Compress
}
catch {
    # 捕获任何错误并输出为JSON格式的错误信息
    $errorMessage = "PowerShell 脚本执行错误: $($_.Exception.Message)"
    $errorDetails = $_ | Out-String
    @{ "error" = $errorMessage; "details" = $errorDetails } | ConvertTo-Json -Depth 5 -Compress
}