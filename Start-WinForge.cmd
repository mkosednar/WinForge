@echo off
rem Dvoklik za zagon WinForge GUI.
start "" "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0Start-WinForge.ps1"
