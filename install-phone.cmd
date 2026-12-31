@echo off
setlocal
set "STUDIO=C:\Program Files\Huawei\DevEco Studio"
set "DEVECO_SDK_HOME=%STUDIO%\sdk"
set "JAVA_HOME=%STUDIO%\jbr"
set "PATH=%STUDIO%\tools\node;%PATH%"
"%STUDIO%\tools\node\node.exe" "%~dp0install-phone.cjs"
set "RESULT=%ERRORLEVEL%"
pause
exit /b %RESULT%
