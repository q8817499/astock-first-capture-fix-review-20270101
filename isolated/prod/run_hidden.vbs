' run_hidden.vbs
' Silent launcher for Windows Task Scheduler.
' Usage: wscript //nologo run_hidden.vbs "C:\path\job.bat" [arg1] [arg2] ...
' Window style 0 = hidden, bWaitOnReturn = True, exit code is passed through.
Option Explicit

Dim sh, fso, cmd, i, arg

If WScript.Arguments.Count < 1 Then
    WScript.Quit 1
End If

Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")

If Not fso.FileExists(WScript.Arguments(0)) Then
    WScript.Quit 2
End If

cmd = """" & WScript.Arguments(0) & """"
For i = 1 To WScript.Arguments.Count - 1
    arg = CStr(WScript.Arguments(i))
    cmd = cmd & " """" & Replace(arg, """"", "\"""") & """""
Next

WScript.Quit sh.Run(cmd, 0, True)
