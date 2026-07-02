#Requires AutoHotkey v2.0

; =============================================================================
; CONFIGURATION SECTION
; =============================================================================
; Define your organization's default domain name (with or without the leading '@')
global TargetDomain := "@example.com"

; Default Google Workspace Org Unit path to move/restore users to
global DefaultOU := "/Enterprise Users"
; =============================================================================

; Hotkey: Ctrl + Shift + L
^+l::
{
    ; Check if the clipboard actually contains text to avoid errors with images/files
    if !A_Clipboard
    {
        ToolTip("Clipboard is empty or contains non-text data.")
        SetTimer () => ToolTip(), -2000 ; Remove tooltip after 2 seconds
        return
    }

    ; Convert the clipboard content to Lowercase
    A_Clipboard := StrLower(A_Clipboard)

    ; Show a small visual confirmation near the mouse
    ToolTip("Clipboard converted to lowercase")
    SetTimer () => ToolTip(), -1000 ; Remove tooltip after 1 second
}


; Hotkey: Ctrl + Shift + F
^+f::
{
    ; 1. Grab Clipboard, Trim whitespace, Convert to Lowercase for the default input
    DefaultInput := ""
    if (A_Clipboard)
        DefaultInput := StrLower(Trim(A_Clipboard))

    ; 2. Input Box to confirm or edit the User ID
    IB := InputBox("Enter User ID (partial is fine):", "GAM Purge Calculator", "w350 h140", DefaultInput)
    if (IB.Result = "Cancel")
        return
    
    UserID := IB.Value
    if (UserID = "")
        return

    ; 3. Visual feedback (cursor wait)
    ToolTip("Querying GAM... please wait...")
    SetSystemCursor("Wait") ; Turn cursor into hourglass

    ; 4. Run the GAM command hidden and capture output to a temp file
    ; We use %A_ComSpec% (cmd.exe) to handle the pipe (|) to findstr
    TempFile := A_Temp "\gam_result_" A_TickCount ".txt"
    
    ; Note: Fetching 'orgUnitPath' as well, in case we want to show where they were
    CommandStr := "gam print users deleted_only fields primaryemail,deletionTime,orgUnitPath | findstr /i " UserID " > " TempFile
    
    try {
        RunWait(A_ComSpec " /c " CommandStr,, "Hide")
    } catch {
        RestoreCursor()
        ToolTip()
        MsgBox("Error running GAM. Is gam.exe in the same folder or System Path?")
        return
    }

    ; 5. Read the result
    RawOutput := ""
    if FileExist(TempFile) {
        RawOutput := FileRead(TempFile)
        FileDelete(TempFile) ; Clean up
    }

    ; Remove Tooltip and restore cursor
    ToolTip()
    RestoreCursor()

    if (RawOutput = "") {
        MsgBox("No deleted user found matching: " UserID)
        return
    }

    ; 6. Parse and Calculate
    FinalMsg := ""
    
    ; Loop through lines (in case a query finds multiple matches)
    Loop Parse, RawOutput, "`n", "`r" 
    {
        CurrentLine := A_LoopField
        if (CurrentLine = "")
            continue

        ; Regex to find the ISO Date (YYYY-MM-DDTHH:MM:SS)
        ; This ignores the milliseconds (.000Z) effectively for the match
        if RegExMatch(CurrentLine, "(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})", &DateMatch)
        {
            IsoDate := DateMatch[1]
            
            ; Convert ISO string to AHK TimeStamp (YYYYMMDDHHMISS)
            AhkTime := StrReplace(IsoDate, "-", "")
            AhkTime := StrReplace(AhkTime, ":", "")
            AhkTime := StrReplace(AhkTime, "T", "")

            ; Add 20 Days (Google's standard retention window for deleted users)
            PurgeTime := DateAdd(AhkTime, 20, "Days")

            ; Format Dates for readability
            PrettyDelDate := FormatTime(AhkTime, "MMM dd, yyyy (hh:mm tt)")
            PrettyPurgeDate := FormatTime(PurgeTime, "dddd, MMMM dd, yyyy")

            ; Append to message
            FinalMsg .= "User: " CurrentLine "`n"
            FinalMsg .= "--------------------------------------------------`n"
            FinalMsg .= "Deleted: " PrettyDelDate "`n"
            FinalMsg .= "PURGE ON: " PrettyPurgeDate "`n`n"
        }
    }

    if (FinalMsg != "") {
        ; --- GUI SECTION FOR RESULTS ---
        ResultGui := Gui(, "Deletion Analysis")
        ResultGui.SetFont("s10", "Segoe UI")
        ResultGui.Add("Text", "w500", FinalMsg)
        
        ; Add Move/Reactivate Button
        BtnReactivate := ResultGui.Add("Button", "w150 h40", "Reactivate Account")
        
        ; Define what happens when clicking Reactivate
        BtnReactivate.OnEvent("Click", (*) => ShowReactivateGui(UserID))
        
        ResultGui.Add("Button", "xp+160 yp w100 h40", "Close").OnEvent("Click", (*) => ResultGui.Destroy())
        ResultGui.Show()
    }
    else {
        MsgBox("User found, but could not parse date:`n" RawOutput)
    }
}

; -----------------------------------------------------------------------------
; Function: Reactivation GUI and Logic
; -----------------------------------------------------------------------------
ShowReactivateGui(InputUserID) {
    ; Normalize the email address before displaying or using it.
    TargetEmail := NormalizeEmail(InputUserID)

    ; Create the GUI for restoration
    RestoreGui := Gui(, "Restore User")
    RestoreGui.SetFont("s9", "Segoe UI")
    
    RestoreGui.Add("Text",, "Target User Email:")
    ; Display the normalized email
    RestoreGui.Add("Edit", "w350 ReadOnly", TargetEmail)
    
    RestoreGui.Add("Text", "xm y+15", "Destination OU (Path):")
    
    ; Default value set to configured DefaultOU
    EditOU := RestoreGui.Add("Edit", "w250 vSelectedOU", DefaultOU)
    
    ; Button to browse TreeView
    BtnBrowse := RestoreGui.Add("Button", "x+10 w90", "Select OU...")
    BtnBrowse.OnEvent("Click", (*) => BrowseOUTree(EditOU))

    RestoreGui.Add("Text", "xm y+20", "Clicking Move will run: gam undelete user ...")

    ; The Move Action
    ; Pass the corrected TargetEmail to the run function
    BtnMove := RestoreGui.Add("Button", "xm y+10 w350 h40", "MOVE / REACTIVATE")
    BtnMove.OnEvent("Click", (*) => RunGamMove(TargetEmail, EditOU.Value, RestoreGui))
    
    RestoreGui.Show()
}

; -----------------------------------------------------------------------------
; Function: Browse OU Tree
; -----------------------------------------------------------------------------
BrowseOUTree(EditControlObj) {
    TreeGui := Gui(, "Select Organizational Unit")
    TreeGui.SetFont("s10", "Segoe UI")
    TreeGui.Add("Text",, "Loading OUs from Google... Please wait.")
    
    TV := TreeGui.Add("TreeView", "w400 h400")
    
    ; Visual feedback while loading
    SetSystemCursor("Wait")
    
    ; Run GAM to get Org Units
    TempOrgFile := A_Temp "\gam_orgs_" A_TickCount ".txt"
    RunWait(A_ComSpec " /c gam print orgs > " TempOrgFile,, "Hide")
    
    if !FileExist(TempOrgFile) {
        RestoreCursor()
        MsgBox("Failed to query OUs.")
        return
    }
    
    OrgContent := FileRead(TempOrgFile)
    FileDelete(TempOrgFile)
    RestoreCursor()
    
    ; Populate TreeView
    TV.Delete()
    ParentMap := Map() ; Map FullPath -> ItemID
    
    ; Sort lines to ensure parents are created before children
    Sort OrgContent 
    
    Loop Parse, OrgContent, "`n", "`r"
    {
        RawLine := A_LoopField
        if (RawLine = "")
            continue
            
        ; Split by comma and take only the first part (the path)
        CurrentPath := StrSplit(RawLine, ",")[1]

        if (CurrentPath = "orgUnitPath") ; Skip CSV header if present
            continue
            
        ; Logic to add to tree
        if (SubStr(CurrentPath, 1, 1) = "/") 
            CurrentPath := SubStr(CurrentPath, 2) ; Remove leading slash for splitting
            
        Parts := StrSplit(CurrentPath, "/")
        ParentID := 0 ; Default to Root
        PartialPath := ""
        
        for Index, Part in Parts {
            PartialPath .= (Index = 1 ? "" : "/") . Part
            
            ; If this node already exists in our map, set it as the parent for the next loop
            if ParentMap.Has(PartialPath) {
                ParentID := ParentMap[PartialPath]
            } else {
                ; Create new node
                ParentID := TV.Add(Part, ParentID, "Expand")
                ParentMap[PartialPath] := ParentID
            }
        }
    }
    
    TreeGui.Add("Button", "w400", "Use Selected").OnEvent("Click", SelectAndClose)
    
    SelectAndClose(*) {
        SelectedID := TV.GetSelection()
        if (SelectedID = 0)
            return
            
        ; Reconstruct path by walking up
        FinalPath := ""
        CurrID := SelectedID
        Loop {
            Text := TV.GetText(CurrID)
            FinalPath := "/" Text FinalPath
            CurrID := TV.GetParent(CurrID)
            if (CurrID = 0)
                break
        }
        
        EditControlObj.Value := FinalPath
        TreeGui.Destroy()
    }
    
    TreeGui.Show()
}

; -----------------------------------------------------------------------------
; Function: Execute Move
; -----------------------------------------------------------------------------
RunGamMove(TargetEmail, OUPath, GuiObj) {
    if (TargetEmail = "" || OUPath = "")
        return

    GuiObj.Hide()
    ToolTip("Executing Undelete and Move... Please Wait.")
    SetSystemCursor("Wait")
    
    ; Construct command: gam undelete user <full_email> ou "/Path"
    ; Quotes around OU Path to handle spaces
    CommandStr := 'gam undelete user ' TargetEmail ' ou "' OUPath '"'
    
    try {
        RunWait(A_ComSpec " /c " CommandStr,, "Hide")
        RestoreCursor()
        ToolTip()
        MsgBox("Account Restored..`nCommand Executed:`n" CommandStr "`n`nCheck GAM console or Google Admin console to verify.")
    } catch as e {
        RestoreCursor()
        ToolTip()
        MsgBox("Error executing move command:`n" e.Message)
    }
    
    GuiObj.Destroy()
}

; -----------------------------------------------------------------------------
; Helper Function: Normalize User ID / Email
; -----------------------------------------------------------------------------
NormalizeEmail(InputID) {
    ; Clean target domain and ensure it has a leading "@"
    CleanDomain := TargetDomain
    if (SubStr(CleanDomain, 1, 1) != "@")
        CleanDomain := "@" CleanDomain
        
    InputID := Trim(InputID)

    ; Case 1: It already ends with the target domain.
    if (SubStr(InputID, -StrLen(CleanDomain)) = CleanDomain)
        return InputID

    ; Case 2: Partial domain (e.g., ends in "@example" when domain is "@example.com")
    DotPos := InStr(CleanDomain, ".")
    if (DotPos > 1) {
        PartialDomain := SubStr(CleanDomain, 1, DotPos - 1) ; e.g., "@example"
        if (SubStr(InputID, -StrLen(PartialDomain)) = PartialDomain) {
            Tld := SubStr(CleanDomain, DotPos) ; e.g., ".com"
            return InputID . Tld
        }
    }

    ; Case 3: It ends in just "@".
    if (SubStr(InputID, -1) = "@")
        return InputID . SubStr(CleanDomain, 2)

    ; Case 4: Default behavior - assume username and append target domain
    return InputID . CleanDomain
}

SetSystemCursor(CursorId) {
    IDC_WAIT := 32514
    CursorHandle := DllCall("LoadCursor", "Ptr", 0, "Int", IDC_WAIT, "Ptr")
    DllCall("SetSystemCursor", "Ptr", CursorHandle, "Int", 32512) ; OCR_NORMAL
}

RestoreCursor() {
    DllCall("SystemParametersInfo", "UInt", 0x0057, "UInt", 0, "Ptr", 0, "UInt", 0) ; SPI_SETCURSORS
}
