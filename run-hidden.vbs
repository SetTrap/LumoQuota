' run-hidden.vbs - launches the LumoQuota tracker with a truly hidden window.
' Rainmeter mouse actions call this instead of powershell.exe directly, because
' powershell.exe is a console app and always flashes a console briefly.
' The script path is validated before use (must exist and be a .ps1) so that a
' crafted argument cannot inject extra command-line switches.
Dim sh, scriptPath, fso
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
If WScript.Arguments.Count = 0 Then
    WScript.Quit 1
End If
scriptPath = WScript.Arguments(0)
If Not fso.FileExists(scriptPath) Then
    WScript.Quit 2
End If
If LCase(Right(scriptPath, 4)) <> ".ps1" Then
    WScript.Quit 3
End If
' 0 = hidden window, False = don't wait
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -File """ & scriptPath & """", 0, False
