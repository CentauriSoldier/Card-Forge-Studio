--[[!
@fqxn CFS.Modules.ProcSys.Save
@desc
<section aria-label="Card Data Saving overview">
<div style="padding:1.6rem;border:1px solid var(--border);border-radius:16px;background:linear-gradient(135deg,var(--surface-raised),var(--surface));margin-bottom:1.5rem"><p style="margin:0;color:var(--accent);font-weight:700;letter-spacing:.08em">CARD FORGE STUDIO · OVERVIEW</p><h2 style="margin:.5rem 0">Card Data Saving</h2><p style="font-size:1.15rem;margin:0">The save service protects the connection between edited card data and disk files.</p></div>
<h3>How it fits into your work</h3><p>It validates and stages CSV and code-column changes, checks for external edits, and manages retained CSV backups.</p>
<h3>Follow the handoffs</h3><div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,260px),1fr));gap:1rem;margin:1rem 0">
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)">Saving is a handoff, not just a button</h3><p style="margin:0">The shared data session supplies the edited source rows. This service turns those rows back into CSV, checks that the encoded data can be read back, and coordinates the data file with code-column definitions. A sorted or filtered screen is a view of the cards; it does not become the order saved to the source file.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)">Checks before replacement</h3><p style="margin:0">The save path checks for outside edits and prepares a backup before replacing existing data. CSV and code-column changes are staged through the editor save machinery. Backup cleanup follows successful replacement. If a save reports a problem, inspect that report before retrying; a successful preview does not itself mean the files have been saved.</p></article>
</div>
<h3>Explore the connected parts</h3><p>These topics explain the nearby pieces of the workflow. Follow a card to see the part it plays.</p><div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,240px),1fr));gap:1rem;margin:1rem 0">
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Modules.ProcSys">Processing System</a></h3><p style="margin:0">ProcSys keeps project files, card values, and the preview working together as you edit.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Modules.ProcSys.CSV">Card Data Processing</a></h3><p style="margin:0">The CSV processor connects entered values with the values used to draw a card.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.Columns">Columns</a></h3><p style="margin:0">Column Management changes the source table structure with a focused interface.</p></article>
</div>
<aside style="padding:1rem 1.2rem;border-left:4px solid var(--accent);background:var(--surface);border-radius:0 10px 10px 0;margin:1.5rem 0"><strong>Good to know</strong><p style="margin:.4rem 0 0">All source rows are saved, including filtered-out rows. A conflict or failed write is reported rather than treated as success.</p></aside>
<p style="color:var(--muted)">Ready for the details? The child entries in the navigation describe individual functions, inputs, and results.</p>
</section>
!]]

-- Write all source rows; grid sorting and filtering do not affect storage.
local wx = require("wx");
local Save = {};

--[[!
@fqxn CFS.Modules.ProcSys.Save.Private.Functions.readFile
@desc Reads a binary file and checks read and close success.
@vis private
@param any pFile File path.
!]]
local function readFile(pFile)
    local hFile = assert(io.open(pFile, "rb"));
    local sText, sError = hFile:read("a");
    local bClosed, sCloseError = hFile:close();
    assert(sText, sError);
    assert(bClosed, sCloseError);
    return sText;
end

--[[!
@fqxn CFS.Modules.ProcSys.Save.Private.Functions.backupFiles
@desc Lists and sorts timestamped CSV backups owned by Studio.
@vis private
@param any pFolder Folder.
!]]
local function backupFiles(pFolder)
    local tFiles  = {};
    local oFolder = wx.wxDir(pFolder);
    local bFound, sName = oFolder:GetFirst("*.csv", wx.wxDIR_FILES);
    while (bFound) do
        if (sName:match("^%d+%-%d+%.csv$")) then tFiles[#tFiles + 1] = sName; end
        bFound, sName = oFolder:GetNext();
    end
    oFolder:delete();
    table.sort(tFiles);
    return tFiles;
end

--[[!
@fqxn CFS.Modules.ProcSys.Save.Private.Functions.temporary
@desc Reserves a closed staging file on the target volume.
@param string pPrefix File prefix.
!]]
local function temporary(pPrefix)
    local oStaging = wx.wxFile();
    local pStaging = wx.wxFileName.CreateTempFileName(pPrefix, oStaging);
    if (oStaging:IsOpened()) then oStaging:Close(); end
    local bStagingClosed = not oStaging:IsOpened();
    oStaging:delete();
    assert(bStagingClosed, "Cannot close the temporary CSV file.");
    assert(pStaging ~= "", "Cannot create a temporary CSV file.");
    return pStaging;
end

--[[!
@fqxn CFS.Modules.ProcSys.Save.Functions.checkPending
@desc Blocks access to a possibly mixed pair until the previous save is reviewed.
@param string pColumns Column metadata path.
!]]
function Save.checkPending(pColumns)
    local pRecovery = pColumns..".pending-save";
    assert(not wx.wxDirExists(pRecovery) and not wx.wxFileExists(pRecovery),
        "An unfinished card save needs review. Check Data.csv and Columns.csv together before moving the recovery record: "..pRecovery);
    return pRecovery;
end

-- A length-delimited recovery record contains data only. Never execute its contents.
local function checksum(sBytes)
    local nHash = 0xcbf29ce484222325;
    for nIndex = 1, #sBytes do
        nHash = (nHash ~ sBytes:byte(nIndex)) * 0x100000001b3;
    end
    return string.pack("<i8", nHash);
end

-- Serialise local saves and recovery. The OS releases ownership on process exit.
local function withLock(pFile, fAction)
    local pFolder = pFile:match("^(.*)[/\\]") or ".";
    local sKey = pFolder:gsub("\\", "/"):lower();
    local oLock = wx.wxSingleInstanceChecker();
    local bOK, vResult = pcall(function()
        local sName = "CFS-Save-"..string.format("%016x", (string.unpack("<i8", checksum(sKey))));
        assert(oLock:Create(sName, pFolder) and not oLock:IsAnotherRunning(),
            "Another save or recovery may be active. Try again when it finishes.");
        return fAction();
    end);
    oLock:delete();
    if (not bOK) then error(vResult, 0); end
    return vResult;
end

-- Verify on disk before publishing either the record or the restored original.
local function publish(pFile, sBytes, fBeforeReplace)
    local pTemp = temporary(pFile..".recover-");
    local bOK, sError = pcall(function()
        local hFile = assert(io.open(pTemp, "wb"));
        local bWritten, sWriteError = hFile:write(sBytes);
        local bClosed, sCloseError = hFile:close();
        assert(bWritten, sWriteError);
        assert(bClosed, sCloseError);
        assert(readFile(pTemp) == sBytes, "Incomplete recovery write.");
        if (fBeforeReplace) then fBeforeReplace(); end
        assert(wx.wxRenameFile(pTemp, pFile, fBeforeReplace ~= nil), "Cannot publish "..pFile);
    end);
    if (not bOK) then
        if (wx.wxFileExists(pTemp)) then wx.wxRemoveFile(pTemp); end
        error(sError, 0);
    end
end

local sFormat = "<s4s4s4s4s4s4s4";
local function record(pData, pColumns, sOldData, sOldColumns, sNewData, sNewColumns)
    local sBody = "CFS1"..string.pack(sFormat, wx.wxGetHostName(), pData, pColumns,
        sOldData, sOldColumns, sNewData, sNewColumns);
    return checksum(sBody)..sBody;
end

--[[!
@fqxn CFS.Modules.ProcSys.Save.Functions.recover
@desc On load, accept a complete pair or undo just the first replacement. Refuse unrecognised files.
@param string pData Card data path.
@param string pColumns Column metadata path.
!]]
function Save.recover(pData, pColumns)
    local pRecord = pColumns..".pending-save";
    if (not wx.wxFileExists(pRecord)) then Save.checkPending(pColumns); return; end
    withLock(pColumns, function()
        local sReview = "Cannot confirm the interrupted save. Review "..pRecord;
        local sBytes = readFile(pRecord);
        assert(sBytes:sub(9, 12) == "CFS1" and checksum(sBytes:sub(9)) == sBytes:sub(1, 8), sReview);
        local bRead, sHost, pSavedData, pSavedColumns, sOldData, sOldColumns, sNewData, sNewColumns, nEnd =
            pcall(string.unpack, sFormat, sBytes, 13);
        assert(bRead and nEnd == #sBytes + 1 and sHost == wx.wxGetHostName()
            and pData == pSavedData and pColumns == pSavedColumns, sReview);

        local sData, sColumns = readFile(pData), readFile(pColumns);
        local bComplete = sData == sNewData and sColumns == sNewColumns;
        if (not bComplete) then
            assert(sColumns == sOldColumns and (sData == sOldData or sData == sNewData), sReview);
            if (sData ~= sOldData) then
                publish(pData, sOldData, function()
                    assert(readFile(pRecord) == sBytes and readFile(pData) == sData
                        and readFile(pColumns) == sOldColumns, sReview);
                end);
            end
        end
        assert(readFile(pData) == (bComplete and sNewData or sOldData)
            and readFile(pColumns) == (bComplete and sNewColumns or sOldColumns)
            and readFile(pRecord) == sBytes, sReview);
        assert(wx.wxRemoveFile(pRecord), "Cannot clear the verified recovery record: "..pRecord);
        pcall(CFS.Log.Note, bComplete and "Confirmed completed card save." or "Recovered the previous saved card data and columns.");
    end);
end

--[[!
@fqxn CFS.Modules.ProcSys.Save.Private.Functions.ensureFolder
@desc Creates missing backup directories one level at a time.
@param string pFolder Backup folder.
!]]
local function ensureFolder(pFolder)
    if (wx.wxDirExists(pFolder)) then return; end
    local pParent = pFolder:match("^(.*)[/\\][^/\\]+$");
    if (pParent and pParent ~= "" and not pParent:match("^%a:$")) then ensureFolder(pParent); end
    assert(wx.wxMkdir(pFolder) or wx.wxDirExists(pFolder), "Cannot create the CSV backup folder: "..pFolder);
end

local function write(pFile, pBackup, tHeaders, tRows, sExpected, tCodeFile)
    assert(#tHeaders > 0, "Cannot save data without headers.");
    local pRecovery = tCodeFile and Save.checkPending(tCodeFile.path);
    local sOriginal = readFile(pFile);
    assert(sOriginal == sExpected, "The CSV changed outside Card Forge Studio. Reload it before saving; your edits have been retained.");
    if (tCodeFile) then
        assert(readFile(tCodeFile.path) == tCodeFile.original, "Columns.csv changed outside Card Forge Studio. Reload it before saving; your edits have been retained.");
    end
    local sCSV;

    if (#tRows > 0) then
        sCSV = FTCSV.encode(tRows, CSV_DELIMITER, {fieldsToKeep = tHeaders,});
    else
        local tQuoted = {};
        for nColumn, sHeader in ipairs(tHeaders) do tQuoted[nColumn] = '"'..sHeader:gsub('"', '""')..'"'; end
        sCSV = table.concat(tQuoted, CSV_DELIMITER).."\r\n";
    end
    if (sOriginal:sub(1, 3) == "\239\187\191") then sCSV = "\239\187\191"..sCSV; end
    local sCheckCSV = #tHeaders == 1 and #tRows > 0 and sCSV:gsub("\r?\n$", "") or sCSV;
    local tCheck, tCheckHeaders = FTCSV.parse(sCheckCSV, CSV_DELIMITER, {loadFromString = true,});
    if (#tRows == 0 and #tHeaders == 1) then
        tCheck = {};
    end
    assert(#tCheck == #tRows and #tCheckHeaders == #tHeaders, "CSV save validation failed.");
    for nColumn, sHeader in ipairs(tHeaders) do
        assert(tCheckHeaders[nColumn] == sHeader, "CSV header order changed while saving.");
        for nRow, tRow in ipairs(tRows) do
            assert(tCheck[nRow][sHeader] == tRow[sHeader],
                "CSV save validation failed at row "..nRow..", column "..nColumn.." ("..sHeader..
                "): encoded data did not read back identically. Save aborted; your edits have been retained.");
        end
    end

    ensureFolder(pBackup);
    local tBackups = backupFiles(pBackup);
    local nNow = os.time();
    local nLatest = #tBackups > 0 and tonumber(tBackups[#tBackups]:match("^(%d+)")) or nil;
    if (not nLatest or nNow - nLatest >= BACKUP_MINIMUM_INTERVAL * 60) then
        local nSuffix = 0;
        local pSnapshot;
        repeat
            pSnapshot = pBackup.."/"..string.format("%012d-%04d.csv", nNow, nSuffix);
            nSuffix = nSuffix + 1;
        until not wx.wxFileExists(pSnapshot)
        -- Only verified copies may participate in the backup interval or rotation.
        local pDraft = temporary(pBackup.."/snapshot-");
        local bCopied, sFailure = pcall(function()
            assert(wx.wxCopyFile(pFile, pDraft, true), "Cannot back up the CSV. Save aborted.");
            assert(readFile(pDraft) == sOriginal, "CSV backup verification failed. Save aborted.");
            assert(wx.wxRenameFile(pDraft, pSnapshot, false), "Cannot publish the CSV backup. Save aborted.");
        end);
        if (not bCopied) then
            if (wx.wxFileExists(pDraft)) then wx.wxRemoveFile(pDraft); end
            error(sFailure, 0);
        end
    end

    local pStaging = temporary(pFile..".saving-");
    local bOK, sError = xpcall(function()
        local hFile = assert(io.open(pStaging, "wb"));
        local bWritten, sWriteError = hFile:write(sCSV);
        local bClosed, sCloseError = hFile:close();
        assert(bWritten, sWriteError);
        assert(bClosed, sCloseError);
        assert(readFile(pStaging) == sCSV, "Temporary CSV verification failed.");
        assert(readFile(pFile) == sOriginal, "The CSV changed during saving. Save aborted.");
        if (tCodeFile) then
            local sColumns = require("ProcSys.CSV").writeColumns(tHeaders, tCodeFile.columns);

            if (sColumns ~= tCodeFile.original) then
                local tModel = require("Windows.Editors.Common").model({
                    {name = "Data.csv", path = pFile, kind = "text"},
                    {name = "Columns.csv", path = tCodeFile.path, kind = "text"},
                });

                tModel.files[1].original = sOriginal;
                tModel.files[1].text = sCSV;
                tModel.files[2].original = tCodeFile.original;
                tModel.files[2].text = sColumns;
                local sRecord = record(pFile, tCodeFile.path, sOriginal, tCodeFile.original, sCSV, sColumns);
                local bPublished = false;
                local bSaved, sFailure = pcall(tModel.save, function()
                    publish(pRecovery, sRecord);
                    bPublished = true;
                    assert(readFile(pRecovery) == sRecord, "Cannot verify the paired save record.");
                end);
                if (bPublished and readFile(pRecovery) == sRecord
                    and readFile(pFile) == (bSaved and sCSV or sOriginal)
                    and readFile(tCodeFile.path) == (bSaved and sColumns or tCodeFile.original)) then
                    assert(wx.wxRemoveFile(pRecovery), "Cannot clear the paired save record: "..pRecovery);
                elseif (bSaved) then
                    error("Saved files changed. Review "..pRecovery);
                end
                if (not bSaved) then error(sFailure, 0); end
                wx.wxRemoveFile(pStaging);
            else
                assert(readFile(tCodeFile.path) == tCodeFile.original, "Columns.csv changed during saving. Save aborted.");
                assert(wx.wxRenameFile(pStaging, pFile, true), "Cannot replace the CSV. Your edits have been retained.");
            end
        else
            assert(wx.wxRenameFile(pStaging, pFile, true), "Cannot replace the CSV. Your edits have been retained.");
        end
    end, debug.traceback);
    if (not bOK) then
        wx.wxRemoveFile(pStaging);
        error(sError, 0);
    end

    -- Prune only our timestamped backups after a successful replacement.
    tBackups = backupFiles(pBackup);
    for nIndex = 1, #tBackups - BACKUP_MAX_FILE_COUNT do
        if (not wx.wxRemoveFile(pBackup.."/"..tBackups[nIndex])) then
            pcall(CFS.Log.Warning, "Could not remove an old CSV backup: "..tBackups[nIndex]);
        end
    end
    return sCSV;
end

--[[!
@fqxn CFS.Modules.ProcSys.Save.Functions.write
@pulsarlua function Save.write
@desc Validates CSV round-trip contents and external edits, creates a verified backup, stages CSV/code-column changes, and prunes old backups after success.
@param any pFile File path.
@param any pBackup CSV backup folder.
@param any tHeaders Ordered column headers.
@param any tRows Source rows to save.
@param any sExpected Last accepted disk contents used to detect external edits.
@param any tCodeFile Code-column file record, or nil.
!]]
function Save.write(pFile, pBackup, tHeaders, tRows, sExpected, tCodeFile)
    return withLock(pFile, function()
        return write(pFile, pBackup, tHeaders, tRows, sExpected, tCodeFile);
    end);
end

--[[!
@fqxn CFS.Modules.ProcSys.Save.Functions.columns
@desc Saves only Columns.csv through the existing staged editor transaction. Nil expected contents creates a missing file without overwriting a file that appears concurrently. Does not write Data.csv.
@param string pFile Metadata path.
@param table tHeaders Data headers.
@param table tTypes Cached column types.
@param string|nil sExpected Last observed bytes, or nil for a missing file.
@return string Saved metadata bytes.
!]]
function Save.columns(pFile, tHeaders, tTypes, sExpected)
    return withLock(pFile, function()
        Save.checkPending(pFile);
        local sColumns = require("ProcSys.CSV").writeColumns(tHeaders, tTypes);
        local Common = require("Windows.Editors.Common");
        if (sExpected == nil) then
            local tModel = Common.model({});
            tModel.files[1] = {name = "Columns.csv", path = pFile, kind = "text", text = sColumns, missing = true};
            tModel.restore(1);
        else
            assert(readFile(pFile) == sExpected, "Columns.csv changed while updating metadata.");
            if (sColumns ~= sExpected) then
                local tModel = Common.model({{name = "Columns.csv", path = pFile, kind = "text"}});
                tModel.files[1].original = sExpected;
                tModel.files[1].text = sColumns;
                tModel.save();
            end
        end
        return sColumns;
    end);
end

return Save;
