Option Explicit

Dim shell, fso, localAppData, profileDir, edgePath, chromePath, appUrl, cmd
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")

appUrl = "https://localhost"
If WScript.Arguments.Count > 0 Then
  If Trim(WScript.Arguments(0)) <> "" Then
    appUrl = Trim(WScript.Arguments(0))
  End If
End If

localAppData = shell.ExpandEnvironmentStrings("%LOCALAPPDATA%")
profileDir = localAppData & "\DreamMusicDesktop\Profile"

edgePath = shell.ExpandEnvironmentStrings("%ProgramFiles(x86)%") & "\Microsoft\Edge\Application\msedge.exe"
If Not fso.FileExists(edgePath) Then
  edgePath = shell.ExpandEnvironmentStrings("%ProgramFiles%") & "\Microsoft\Edge\Application\msedge.exe"
End If

chromePath = shell.ExpandEnvironmentStrings("%ProgramFiles%") & "\Google\Chrome\Application\chrome.exe"
If Not fso.FileExists(chromePath) Then
  chromePath = shell.ExpandEnvironmentStrings("%ProgramFiles(x86)%") & "\Google\Chrome\Application\chrome.exe"
End If

If fso.FileExists(edgePath) Then
  cmd = """" & edgePath & """ --app=" & appUrl & " --user-data-dir=""" & profileDir & """ --window-size=1360,860 --ignore-certificate-errors"
  shell.Run cmd, 1, False
ElseIf fso.FileExists(chromePath) Then
  cmd = """" & chromePath & """ --app=" & appUrl & " --user-data-dir=""" & profileDir & """ --window-size=1360,860 --ignore-certificate-errors"
  shell.Run cmd, 1, False
Else
  shell.Run appUrl, 1, False
End If
