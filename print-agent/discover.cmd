@echo off
powershell.exe -NoProfile -NonInteractive -Command "Get-Printer | Select-Object Name,DriverName,PortName,PrinterStatus | Format-Table -AutoSize"
