@echo off
rem Double-click this file to set up Meteor Rush and open it in Roblox Studio.
rem It runs scripts\start.ps1 without changing your PowerShell security settings.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\start.ps1"
if errorlevel 1 pause
