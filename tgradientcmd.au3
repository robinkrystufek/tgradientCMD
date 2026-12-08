#NoTrayIcon
#AutoIt3Wrapper_Change2CUI=y
#include <FileConstants.au3>
#include <StringConstants.au3>
#include <Misc.au3>
#include "tgradient_comm.au3"

Global Const $KEY_INTERVAL_MS = 500
Global Const $STARTUP_TIMEOUT_MS = 10000
Global $g_hLog = -1

OnAutoItExitRegister("_Cleanup")
Exit _Main()

Func _Main()
    Local $sPath = $CmdLineRaw
    If $CmdLine[0] = 1 Then $sPath = $CmdLine[1]
    If $sPath = "" Then
        ConsoleWriteError("Usage: tgradientcmd <protocol-file>" & @CRLF)
        Return 1
    EndIf

    If _Singleton("tgradientCMD-keypad", 1) = 0 Then
        ConsoleWriteError("Another tgradientCMD instance is running." & @CRLF)
        Return 1
    EndIf

    If Not _OpenLog() Then Return 1
    statusUpdate("Initializing tgradientcmd")

    Local $hProtocol = FileOpen($sPath, $FO_READ)
    If $hProtocol = -1 Then
        statusUpdate("Unable to open protocol: " & $sPath)
        Return 1
    EndIf
    Local $sProtocol = FileRead($hProtocol)
    Local $iReadError = @error
    FileClose($hProtocol)
    If $iReadError = 1 Or $sProtocol = "" Then
        statusUpdate("Protocol is empty or unreadable: " & $sPath)
        Return 1
    EndIf

    If Not _Connect() Then Return 1
    If Not _SendButtons($sProtocol) Then Return 1
    Return 0
EndFunc

Func _OpenLog()
    Local $sStamp = @YEAR & @MON & @MDAY & " " & @HOUR & @MIN & @SEC
    Local $sLogDir = @ScriptDir & "\log\" & $sStamp
    ; Preserve earlier logs if another run starts in the same second.
    Local $sBase = $sLogDir, $iSuffix = 1
    While FileExists($sLogDir)
        $sLogDir = $sBase & "-" & $iSuffix
        $iSuffix += 1
    WEnd
    $g_hLog = FileOpen($sLogDir & "\" & $sStamp & " status.log", BitOR($FO_OVERWRITE, $FO_CREATEPATH))
    If $g_hLog = -1 Then
        ConsoleWriteError("Unable to create status log: " & $sLogDir & @CRLF)
        Return False
    EndIf
    Return True
EndFunc

Func _Connect()
    Local $sPort = IniRead(@ScriptDir & "\default.cfg", "general", "comport", "1")
    Local $sError = ""
    If Not StringRegExp($sPort, "^[1-9][0-9]*$") Then
        statusUpdate("Invalid COM port in default.cfg: " & $sPort)
        Return False
    EndIf

    If _CommSetDllPath(@ScriptDir & "\commg.dll") = -1 Then
        statusUpdate("Missing commg.dll in " & @ScriptDir)
        Return False
    EndIf
    statusUpdate("Establishing connection to instrument")
    If _CommSetPort(Number($sPort), $sError, 9600, 8, 0, 1, 0) = 0 Then
        statusUpdate("Unable to connect to client COM" & $sPort & ": " & $sError)
        Return False
    EndIf

    Local $sResponse = _CommGetLine(@CR, 0, $STARTUP_TIMEOUT_MS)
    Local $iError = @error
    _CommClearInputBuffer()
    If $iError <> 0 Or StringStripWS($sResponse, $STR_STRIPALL) = "" Then
        statusUpdate("COM" & $sPort & " open; startup response not confirmed")
    Else
        statusUpdate("T-Gradient ready at COM" & $sPort & ", response: " & StringStripWS($sResponse, BitOR($STR_STRIPLEADING, $STR_STRIPTRAILING)))
    EndIf
    Return True
EndFunc

Func _SendButtons($sProtocol)
    Local $aKeys[6] = ["A", "B", "D", "8", "6", "2"]
    Local $aNames[6] = ["A", "B", "D", "up", "right", "down"]
    ; Normalize Windows CRLF, Unix LF and legacy CR files.
    $sProtocol = StringReplace(StringReplace($sProtocol, @CRLF, @LF), @CR, @LF)
    Local $aLines = StringSplit($sProtocol, @LF, $STR_NOCOUNT)
    Local $iSent = 0, $sLine
    For $sLine In $aLines
        Local $sKey = StringStripWS($sLine, BitOR($STR_STRIPLEADING, $STR_STRIPTRAILING))
        If $sKey = "" Then ContinueLoop
        Local $iButton = -1
        For $i = 0 To UBound($aKeys) - 1
            If $sKey = $aKeys[$i] Then
                $iButton = $i
                ExitLoop
            EndIf
        Next
        If $iButton = -1 Then
            statusUpdate("Unknown button '" & $sKey & "', unable to parse")
        Else
            Local $iResult = _CommSendString("PUSH" & ($iButton + 1) & @LF, 1)
            Local $iError = @error
            If $iError <> 0 Or $iResult <> 1 Then
                statusUpdate("Serial transmission failed for " & $aNames[$iButton] & "; stopping sequence")
                Return False
            EndIf
            statusUpdate("Push " & $aNames[$iButton])
            $iSent += 1
        EndIf
        Sleep($KEY_INTERVAL_MS)
        _CommClearInputBuffer()
    Next
    If $iSent = 0 Then
        statusUpdate("No valid buttons in protocol")
        Return False
    EndIf
    statusUpdate("Transmission ended")
    Return True
EndFunc

Func statusUpdate($sText, $iDummy = 0)
    Local $sLine = @YEAR & "/" & @MON & "/" & @MDAY & " " & @HOUR & ":" & @MIN & ":" & @SEC & ": " & $sText & @CRLF
    If $g_hLog <> -1 Then
        If FileWrite($g_hLog, $sLine) = 0 Or FileFlush($g_hLog) = 0 Then
            ConsoleWriteError("Status log write failed: " & $sLine)
        EndIf
    Else
        ConsoleWriteError($sLine)
    EndIf
EndFunc

Func _Cleanup()
    If $fPortOpen Then _CommClosePort(True)
    If $g_hLog <> -1 Then
        statusUpdate("Exiting")
        FileClose($g_hLog)
        $g_hLog = -1
    EndIf
EndFunc
