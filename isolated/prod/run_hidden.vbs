' Run a batch file with hidden window and propagate its exit code to the caller
' Usage: wscript.exe //nologo run_hidden.vbs "C:\path\to\script.bat" [args...]
Option Explicit
Dim sh, cmd, i, rc
Set sh = CreateObject("WScript.Shell")
If WScript.Arguments.Count = 0 Then
    WScript.Quit 87
End If
cmd = Chr(34) & WScript.Arguments(0) & Chr(34)
For i = 1 To WScript.Arguments.Count - 1
    cmd = cmd & " " & Chr(34) & WScript.Arguments(i) & Chr(34)
Next
rc = sh.Run(cmd, 0, True)
WScript.Quit rc
