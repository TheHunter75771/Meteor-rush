@echo off
rem Double-click this file to upload new meshes from the meshes folder to Roblox.
rem See "Uploading meshes" in README.md. Add -ResetKey to enter a new API key,
rem or -Only drones to upload just one folder of the meshes folder.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\upload-meshes.ps1" %*
pause
