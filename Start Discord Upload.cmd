@echo off
title World Buff Shot - Discord uploader
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0DiscordUpload.ps1" %*
pause
