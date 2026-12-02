-- Live WX renderer. Card pixels are rebuilt only when their dirty flag is set.
-- The retained AMS implementation below documents the original UI and export paths.
-- TODO Port export targets and ruler settings from the retained implementation.
local wx            = require("wx");
local FontStyle     = CFS.FontStyle;
local GetFontStyle  = FontStyle.Get;
local floor         = math.floor;
local Forge         = {};
--Native graphics surfaces follow their source bitmap lifetimes.
local _tGraphicsBitmaps = setmetatable({}, {__mode = "k"});
local _tImages      = {};
local _tCircularImages = setmetatable({}, {__mode = "k"});
local _tOvalImages = setmetatable({}, {__mode = "k"});
local _tCroppedImages = setmetatable({}, {__mode = "k"});
local _tTintedImages = setmetatable({}, {__mode = "k"});
local _tRetiredVariants = {};
local _bImagePrecache = false;
local _bImagePrecacheLoading = false;
local _nImageBudget = 0;
local _nImageUse = 0;
local _tPrecacheFiles, _tPrecacheFolders = {}, {};
local _nPrecacheFile = 1;
local _tImageFolders = {};
local _sImageSettings;
local _tPrecacheSeenFolders, _tPrecacheSeenFiles = {}, {};
local _nPrecacheFailed, _nPrecacheMissing = 0, 0;
local _oPrecacheFolder;
local _pPrecacheFolder;
local _oPrecacheClock = wx.wxStopWatch();
local _tImageChecks = {};
local _nImageCheck = 1;
local _sPrecacheStatus = "Disabled";

local _tActiveRow;
local _oBitmap;
local _D, _Object, _InternalDC;
local _fDraw, _fDrawBack;
local _fPreviewRenderer;
local _bAutoUpdateStyle = false;
local _bRedrawCard   = false;
local _bRedrawUtil   = false;
local _bRedrawCanvas = false;
local _bDrawBlocked  = false;
local _bDrawBusy     = false;
local _bDrawBack     = false;
local _nWidth       = 1;
local _nHeight      = 1;
local _nRevision    = 0;
local _oAssetClock  = wx.wxStopWatch();

--[[!
@fqxn CFS.Modules.Forge.Private.Functions.nativeColour
@desc Converts a packed RGBA number to a native color or passes through an existing native color value.
@param any vColour Value supplied as vColour.
@vis private
!]]
local function nativeColour(vColour)
    if (rawtype(vColour) == "number") then
        return wx.wxColour((vColour >> 24) & 255, (vColour >> 16) & 255, (vColour >> 8) & 255, vColour & 255);
    end
    return vColour;
end

--[[!
@fqxn CFS.Modules.Forge.Private.Functions.drawingContext
@desc Adapts graphics and device contexts to the drawing callbacks used by card scripts.
@param any oGC Value supplied as oGC.
@param any oDC Value supplied as oDC.
@vis private
!]]
local function drawingContext(oGC, oDC)
    local tContext = {};
    local oFont    = wx.wxNORMAL_FONT;
    local oColour  = wx.wxBLACK;

    --[[!
    @fqxn CFS.Modules.Forge.Private.Functions.tContext_SetDrawingFont
    @desc Installs the drawing font in both native contexts.
    @param any oNewFont Value supplied as oNewFont.
    @vis private
    !]]
    -- Preserve parent clipping/transforms, including fitted text scaling.
    function tContext.WithTextTransform(nX, nY, nAngle, fDraw)
        oGC:PushState();
        oGC:Translate(nX, nY);
        oGC:Rotate(-math.rad(nAngle));
        local bOK, vError = pcall(fDraw);
        oGC:PopState();
        if (not bOK) then error(vError, 0); end
    end

    function tContext.WithTextClip(nX, nY, nWidth, nHeight, fDraw)
        oGC:PushState();
        oGC:Clip(nX, nY, nWidth, nHeight);
        local bOK, vError = pcall(fDraw);
        oGC:PopState();
        if (not bOK) then error(vError, 0); end
    end

    function tContext.SetDrawingFont(oNewFont)
        oFont = oNewFont;
        oGC:SetFont(oFont, oColour);
        oDC:SetFont(oFont);
    end

    --[[!
    @fqxn CFS.Modules.Forge.Private.Functions.tContext_SetFilteringMode
    @desc Compatibility hook; native alpha composition is already configured.
    @vis private
    !]]
    function tContext.SetFilteringMode()
        -- WX graphics context uses alpha composition for the card layer.
    end

    --[[!
    @fqxn CFS.Modules.Forge.Private.Functions.tContext_GetTextWidth
    @desc Returns the native measured width of text converted to a string.
    @param any sText Value supplied as sText.
    @vis private
    !]]
    function tContext.GetTextWidth(sText)
        local nWidth = oGC:GetTextExtent(tostring(sText));
        return nWidth;
    end

    --[[!
    @fqxn CFS.Modules.Forge.Private.Functions.tContext_GetTextHeight
    @desc Returns the native measured height of text converted to a string.
    @param any sText Value supplied as sText.
    @vis private
    !]]
    function tContext.GetTextHeight(sText)
        local nWidth, nHeight = oGC:GetTextExtent(tostring(sText));
        return nHeight;
    end

    --[[!
    @fqxn CFS.Modules.Forge.Private.Functions.tContext_DrawTextOverlay
    @desc Draws a cached Style overlay bitmap at its mask-relative origin. The caller supplies transforms; bitmap ownership remains with TextEffects.
    @vis private
    !]]
    function tContext.DrawTextOverlay(oBitmap, nX, nY, nWidth, nHeight)
        oGC:DrawBitmap(oBitmap, nX, nY, nWidth, nHeight);
    end

    --[[!
    @fqxn CFS.Modules.Forge.Private.Functions.tContext_DrawText
    @desc Sets the supplied text color and draws an unrotated text string.
    @param any nX Value supplied as nX.
    @param any nY Value supplied as nY.
    @param any sText Value supplied as sText.
    @param any oTextColour Value supplied as oTextColour.
    @vis private
    !]]
    function tContext.DrawText(nX, nY, sText, oTextColour)
        oColour = nativeColour(oTextColour) or oColour;
        oGC:SetFont(oFont, oColour);
        oGC:DrawText(tostring(sText), nX, nY);
    end

    --[[!
    @fqxn CFS.Modules.Forge.Private.Functions.tContext_DrawAngledText
    @desc Sets the supplied text color and draws text rotated by the supplied angle in degrees.
    @param any nX Value supplied as nX.
    @param any nY Value supplied as nY.
    @param any sText Value supplied as sText.
    @param any nAngle Value supplied as nAngle.
    @param any oTextColour Value supplied as oTextColour.
    @vis private
    !]]
    function tContext.DrawAngledText(nX, nY, sText, nAngle, oTextColour)
        oColour = nativeColour(oTextColour) or oColour;
        oGC:SetFont(oFont, oColour);
        oGC:DrawText(tostring(sText), nX, nY, math.rad(nAngle or 0));
    end

    --[[!
    @fqxn CFS.Modules.Forge.Private.Functions.tContext_DrawRectangle
    @desc Draws a filled rectangle without an outline.
    @param any nX Value supplied as nX.
    @param any nY Value supplied as nY.
    @param any nWidth Value supplied as nWidth.
    @param any nHeight Value supplied as nHeight.
    @param any oFill Value supplied as oFill.
    @vis private
    !]]
    function tContext.DrawRectangle(nX, nY, nWidth, nHeight, oFill)
        oGC:SetPen(wx.wxTRANSPARENT_PEN);
        oGC:SetBrush(wx.wxBrush(nativeColour(oFill)));
        oGC:DrawRectangle(nX, nY, nWidth, nHeight);
    end

    --[[!
    @fqxn CFS.Modules.Forge.Private.Functions.tContext_DrawTextBackground
    @desc Draws a padded text background in a temporarily translated and rotated graphics state.
    @param any nX Value supplied as nX.
    @param any nY Value supplied as nY.
    @param any nWidth Value supplied as nWidth.
    @param any nHeight Value supplied as nHeight.
    @param any nPadding Value supplied as nPadding.
    @param any oFill Value supplied as oFill.
    @param any nAngle Value supplied as nAngle.
    @vis private
    !]]
    function tContext.DrawTextBackground(nX, nY, nWidth, nHeight, nPadding, oFill, nAngle)
        oGC:PushState();
        oGC:Translate(nX, nY);
        oGC:Rotate(-math.rad(nAngle));
        tContext.DrawRectangle(-nPadding, -nPadding, nWidth + 2 * nPadding, nHeight + 2 * nPadding, oFill);
        oGC:PopState();
    end
    --[[!
    @fqxn CFS.Modules.Forge.Private.Functions.tContext_WithScale
    @desc Draws one fitted line in a temporary graphics transform and restores it after errors.
    @vis private
    !]]
    function tContext.WithScale(nX, nY, nScale, fDraw)
        oGC:PushState();
        oGC:Translate(nX, nY);
        oGC:Scale(nScale, nScale);
        local bOK, vError = pcall(fDraw);
        oGC:PopState();
        if (not bOK) then error(vError, 0); end
    end

    --[[!
    @fqxn CFS.Modules.Forge.Private.Functions.tContext_WithRotation
    @desc Draws around a card-space pivot in a temporary clockwise rotation and restores the graphics state after errors.
    @param number nX Horizontal pivot in card pixels.
    @param number nY Vertical pivot in card pixels.
    @param number nAngle Clockwise angle in degrees.
    @param function fDraw Draw callback using pivot-relative coordinates.
    @ret void none No values returned.
    @vis private
    !]]
    function tContext.WithRotation(nX, nY, nAngle, fDraw)
        oGC:PushState();
        oGC:Translate(nX, nY);
        oGC:Rotate(math.rad(nAngle));
        local bOK, vError = pcall(fDraw);
        oGC:PopState();
        if (not bOK) then error(vError, 0); end
    end

    --[[!
    @fqxn CFS.Modules.Forge.Private.Functions.tContext_GetOutputInfo
    @desc Returns native card width and height to drawing scripts.
    @vis private
    !]]
    function tContext.GetOutputInfo()
        return {Width = _nWidth, Height = _nHeight,};
    end

    --[[!
    @fqxn CFS.Modules.Forge.Private.Functions.tContext_DrawImage
    @desc Draws a bitmap using supplied dimensions or its native dimensions.
    @param any oImage Value supplied as oImage.
    @param any nX Value supplied as nX.
    @param any nY Value supplied as nY.
    @param any nWidth Value supplied as nWidth.
    @param any nHeight Value supplied as nHeight.
    @vis private
    !]]
    function tContext.DrawImage(oImage, nX, nY, nWidth, nHeight, bCacheSurface)
        --Direct callers may mutate their wxBitmap. Only Forge-owned immutable images opt in.
        if (not bCacheSurface) then
            oGC:DrawBitmap(oImage, nX, nY, nWidth or oImage:GetWidth(), nHeight or oImage:GetHeight());
            return;
        end
        local oSurface = _tGraphicsBitmaps[oImage];
        if (not oSurface) then
            oSurface = oGC:CreateBitmap(oImage);
            _tGraphicsBitmaps[oImage] = oSurface;
        end
        oGC:DrawBitmap(oSurface, nX, nY, nWidth or oImage:GetWidth(), nHeight or oImage:GetHeight());
    end

    return tContext;
end

--[[!
@fqxn CFS.Modules.Forge.Private.Functions.resolveImage
@desc Validates a game-relative image path and selects the bundled missing-image fallback when needed.
@param any sRelative Value supplied as sRelative.
@vis private
!]]
local function resolveImage(sRelative)
    assert(rawtype(sRelative) == "string", "Image path must be a string.");
    local sPath = sRelative:gsub("\\", "/");
    assert(not sPath:match("^/") and not sPath:find(":", 1, true), "Image path must be relative to the game.");
    local tParts = {};

    for sPart in sPath:gmatch("[^/]+") do
        if (sPart == "..") then
            assert(#tParts > 0, "Image path leaves the game folder.");
            tParts[#tParts] = nil;
        elseif (sPart ~= ".") then
            tParts[#tParts + 1] = sPart;
        end
    end

    local pFile = io.normalizepath(FS.GetResourceRoot().."/"..table.concat(tParts, "/"));
    local tInfo = io.stat(pFile);
    return tInfo and tInfo.Identity or pFile;
end

--[[!
@fqxn CFS.Modules.Forge.Private.Functions.imageStamp
@desc Builds an image modification signature or returns the missing-file marker.
@param any pFile Value supplied as pFile.
@vis private
!]]
local function imageStamp(pFile)
    local oFile = wx.wxFileName(pFile);
    local oTime = oFile:GetModificationTime();
    if (not oTime:IsValid()) then return "missing" end
    return tostring(oTime:GetTicks())..":"..tostring(oTime:GetMillisecond())..":"..oFile:GetSize():ToString();
end

--Native pixels are estimated at four bytes per pixel, including each retained graphics copy.
--The budget controls retained image-cache resources, not transient renders or process memory.
local function imageBitmaps(tImage)
    local tBitmaps = {[tImage.bitmap] = true};
    local oCircle = _tCircularImages[tImage];
    if (oCircle) then tBitmaps[oCircle] = true; end
    for _, tCache in ipairs({_tOvalImages, _tCroppedImages, _tTintedImages}) do
        for sKey, oBitmap in pairs(tCache[tImage] or {}) do
            if (sKey ~= "count") then tBitmaps[oBitmap] = true; end
        end
    end
    return tBitmaps;
end

local function releaseImageBitmap(oBitmap)
    local oSurface = _tGraphicsBitmaps[oBitmap];
    if (oSurface) then _tGraphicsBitmaps[oBitmap] = nil; oSurface:delete(); end
    oBitmap:delete();
end

local function releaseImage(pFile)
    local tImage = _tImages[pFile];
    if (not tImage) then return; end
    for oBitmap in pairs(imageBitmaps(tImage)) do releaseImageBitmap(oBitmap); end
    _tCircularImages[tImage], _tOvalImages[tImage], _tCroppedImages[tImage], _tTintedImages[tImage] = nil, nil, nil, nil;
    _tImages[pFile] = nil;
end

local function imageCacheUsage()
    local nBytes, nCount = 0, 0;
    for _, tImage in pairs(_tImages) do
        nCount = nCount + 1;
        for oBitmap in pairs(imageBitmaps(tImage)) do
            nBytes = nBytes + oBitmap:GetWidth() * oBitmap:GetHeight() * 4 * (_tGraphicsBitmaps[oBitmap] and 2 or 1);
        end
    end
    return nBytes, nCount;
end

local function trimImageCache(nLimit)
    --Retired variants can still be referenced by the current graphics context until its render ends.
    for _, tVariants in ipairs(_tRetiredVariants) do
        for sKey, oBitmap in pairs(tVariants) do
            if (sKey ~= "count") then releaseImageBitmap(oBitmap); end
        end
    end
    _tRetiredVariants = {};
    local nBytes = imageCacheUsage();
    if (nBytes <= nLimit) then return; end
    local tFiles = {};
    for pFile, tImage in pairs(_tImages) do tFiles[#tFiles + 1] = {path = pFile, use = tImage.use or 0}; end
    table.sort(tFiles, function(tLeft, tRight)
        if (tLeft.use == tRight.use) then return tLeft.path < tRight.path; end
        return tLeft.use < tRight.use;
    end);
    for _, tFile in ipairs(tFiles) do
        local tImage = _tImages[tFile.path];
        local nReleased = 0;
        for oBitmap in pairs(imageBitmaps(tImage)) do
            nReleased = nReleased + oBitmap:GetWidth() * oBitmap:GetHeight() * 4 * (_tGraphicsBitmaps[oBitmap] and 2 or 1);
        end
        releaseImage(tFile.path); nBytes = nBytes - nReleased;
        if (nBytes <= nLimit) then break; end
    end
end

--[[!
@fqxn CFS.Modules.Forge.Functions.GetImagePrecacheSettings
@desc Reads this card set's Info.ini. An absent folder count defaults to the set root; a saved zero means an intentionally empty list. No settings are written here.
!]]
function Forge.GetImagePrecacheSettings()
    local pInfo = FS.CardSet and FS.CardSet.Info;
    local function value(sKey)
        return pInfo and pInfo ~= "" and INIFile.GetValue(pInfo, "SETTINGS", sKey) or "";
    end
    local tFolders = {};
    local sCount = value("ImagePrecacheFolderCount");
    if (sCount == "") then
        if (FS.CardSet and FS.CardSet.Root and FS.CardSet.Root ~= "") then tFolders[1] = FS.CardSet.Root; end
    else
        local nCount = tonumber(sCount);
        assert(nCount and nCount >= 0 and nCount < math.huge and nCount % 1 == 0 and
            nCount <= #INIFile.GetValueNames(pInfo, "SETTINGS"), "Invalid precache folder count.");
        for nFolder = 1, nCount do
            local pFolder = value("ImagePrecacheFolder"..nFolder);
            if (pFolder ~= "") then tFolders[#tFolders + 1] = pFolder; end
        end
    end
    local nGB = tonumber(value("ImagePrecacheGB")) or 1;
    assert(nGB == nGB and nGB >= 0 and nGB <= 214748364.6, "Invalid image-cache budget.");
    for nFolder, pFolder in ipairs(tFolders) do
        tFolders[nFolder] = FS.ResolvePrecachePath(pFolder, "directory");
    end
    return {enabled = value("ImagePrecacheEnabled") == "1", gb = nGB, folders = tFolders};
end

local function resetImagePrecache()
    _oPrecacheFolder = nil;
    _tPrecacheFiles, _tPrecacheFolders, _nPrecacheFile = {}, {}, 1;
    _tPrecacheSeenFolders, _tPrecacheSeenFiles = {}, {};
    _nPrecacheFailed, _nPrecacheMissing = 0, 0;
    if (_bImagePrecache) then
        for nFolder = #_tImageFolders, 1, -1 do
            local _, pFolder = FS.ResolvePrecachePath(_tImageFolders[nFolder], "directory");
            _tPrecacheFolders[#_tPrecacheFolders + 1] = pFolder;
        end
    end
    _sPrecacheStatus = _bImagePrecache and (_nImageBudget == 0 and "Budget reached" or "Pending") or "Disabled";
end

--[[!
@fqxn CFS.Modules.Forge.Functions.ConfigureImagePrecache
@desc Applies the retained image-cache budget in decimal GB. Shrinking evicts least-recently-used images; disabling releases cached images. Remaining files are reconsidered when enabled or the budget changes. Source files are never written.
@param boolean bEnabled Enable image precaching.
@param number nGB Retained image-cache budget; one GB is 1000000000 bytes.
@param table tFolders Optional explicit VFS folder list; an empty table means no preload roots.
!]]
function Forge.ConfigureImagePrecache(bEnabled, nGB, tFolders)
    assert(rawtype(nGB) == "number" and nGB == nGB and nGB >= 0 and nGB <= 214748364.6, "Invalid image-cache budget.");
    assert(not _bDrawBusy, "Cannot change image-cache settings during rendering.");
    tFolders = tFolders or Forge.GetImagePrecacheSettings().folders;
    local tPaths, tSeen = {}, {};
    for _, pFolder in ipairs(tFolders) do
        assert(rawtype(pFolder) == "string" and pFolder ~= "" and not pFolder:find("[%z\r\n]"), "Invalid precache folder.");
        local pPath = FS.ResolvePrecachePath(pFolder, "directory");
        local sKey = package.config:sub(1, 1) == "\\" and pPath:lower() or pPath;
        if (not tSeen[sKey]) then tSeen[sKey] = true; tPaths[#tPaths + 1] = pPath; end
    end
    local sFolders = table.concat(tPaths, "\0");
    local sSettings = tostring(not not bEnabled).."\0"..tostring(nGB).."\0"..sFolders;
    if (sSettings == _sImageSettings) then return; end
    if (sFolders ~= table.concat(_tImageFolders, "\0")) then trimImageCache(0); end
    _tImageFolders, _sImageSettings = tPaths, sSettings;
    local bWasEnabled = _bImagePrecache;
    _bImagePrecache, _nImageBudget = not not bEnabled, floor(nGB * 1000000000);
    if (_bImagePrecache) then trimImageCache(_nImageBudget);
    elseif (bWasEnabled) then trimImageCache(0); end
    resetImagePrecache();
end

--[[!
@fqxn CFS.Modules.Forge.Functions.GetImageCacheState
@desc Returns decimal-byte memory availability, configured budget and estimated retained image pixels, including variants and graphics copies.
!]]
function Forge.GetImageCacheState()
    local nBytes, nCount = imageCacheUsage();
    local nAvailable = tonumber(wx.wxGetFreeMemory():ToString());
    return {enabled = _bImagePrecache, budget = _nImageBudget, bytes = nBytes, count = nCount,
        available = nAvailable and nAvailable >= 0 and nAvailable or nil, status = _sPrecacheStatus,
        failed = _nPrecacheFailed, missing = _nPrecacheMissing,
        discovered = #_tPrecacheFiles, processed = math.min(#_tPrecacheFiles, _nPrecacheFile - 1),
        scanning = _oPrecacheFolder ~= nil or #_tPrecacheFolders > 0,
        finished = _sPrecacheStatus == "Budget reached" or
            not _oPrecacheFolder and #_tPrecacheFolders == 0 and _nPrecacheFile > #_tPrecacheFiles};
end

local function preloadImage(bImmediate)
    if (not _bImagePrecache or _nImageBudget == 0 or not bImmediate and (_oPrecacheClock:Time() < 100 or wx.wxGetMouseState():LeftIsDown())) then return; end
    _oPrecacheClock:Start();
    --Use existing nonrecursive filesystem listing; validate canonical targets before descending.
    for nEntry = 1, 64 do
        if (not _oPrecacheFolder) then
            local pRequested = table.remove(_tPrecacheFolders);
            if (not pRequested) then break; end
            local bOK, _, pFolder = pcall(FS.ResolvePrecachePath, pRequested, "directory");
            if (bOK) then
                local sKey = package.config:sub(1, 1) == "\\" and pFolder:lower() or pFolder;
                if (not _tPrecacheSeenFolders[sKey]) then
                    _tPrecacheSeenFolders[sKey] = true;
                    local tEntries = io.list(pFolder, false);
                    if (tEntries) then _oPrecacheFolder = {entries = tEntries, index = 1};
                    else _nPrecacheMissing = _nPrecacheMissing + 1; end
                end
            else _nPrecacheMissing = _nPrecacheMissing + 1; end
        end
        if (_oPrecacheFolder) then
            local pEntry = _oPrecacheFolder.entries[_oPrecacheFolder.index];
            _oPrecacheFolder.index = _oPrecacheFolder.index + 1;
            if (not pEntry) then _oPrecacheFolder = nil;
            else
                local bOK, _, pPath, tInfo = pcall(FS.ResolvePrecachePath, pEntry);
                if (bOK and tInfo.Kind == "directory") then
                    _tPrecacheFolders[#_tPrecacheFolders + 1] = pPath;
                elseif (bOK and tInfo.Kind == "file") then
                    local sExtension = (pPath:match("%.([^%.]+)$") or ""):lower();
                    if (sExtension == "png" or sExtension == "jpg" or sExtension == "jpeg" or sExtension == "bmp" or sExtension == "gif" or sExtension == "tif" or sExtension == "tiff") then
                        local sKey = package.config:sub(1, 1) == "\\" and pPath:lower() or pPath;
                        if (not _tPrecacheSeenFiles[sKey]) then
                            _tPrecacheSeenFiles[sKey] = true;
                            _tPrecacheFiles[#_tPrecacheFiles + 1] = pPath;
                        end
                    end
                elseif (not bOK) then _nPrecacheMissing = _nPrecacheMissing + 1; end
            end
        end
    end
    local nUsed = imageCacheUsage();
    if (nUsed >= _nImageBudget) then _sPrecacheStatus = "Budget reached"; return; end
    local nAvailable = tonumber(wx.wxGetFreeMemory():ToString());
    if (nAvailable and nAvailable >= 0 and nAvailable < 512000000) then _sPrecacheStatus = "Waiting for available memory"; return; end
    --One decode per idle turn; native decoding itself cannot be interrupted.
    for nEntry = 1, 64 do
        local pFile = _tPrecacheFiles[_nPrecacheFile];
        if (not pFile) then
            _sPrecacheStatus = (_oPrecacheFolder or #_tPrecacheFolders > 0) and "Scanning" or "Finished within budget";
            return;
        end
        _nPrecacheFile = _nPrecacheFile + 1;
        local bContained, _, pTarget = pcall(FS.ResolvePrecachePath, pFile, "file");
        if (not bContained) then _nPrecacheMissing = _nPrecacheMissing + 1; end
        pFile = bContained and pTarget or pFile;
        if (bContained and not _tImages[pFile]) then
            --PNG dimensions permit rejecting over-budget artwork before allocating its pixels.
            local nEstimate;
            local oFile = io.open(pFile, "rb");
            if (oFile) then
                local sHeader = oFile:read(24); oFile:close();
                if (sHeader and #sHeader == 24 and sHeader:sub(1, 8) == "\137PNG\r\n\26\n") then
                    local nWidth, nHeight = string.unpack(">I4I4", sHeader, 17);
                    nEstimate = nWidth * 1.0 * nHeight * 4;
                end
            end
            if (nEstimate and nEstimate <= _nImageBudget - nUsed and nAvailable and nAvailable >= 0 and nEstimate * 2 > nAvailable - 512000000) then
                _nPrecacheFile = _nPrecacheFile - 1;
                _sPrecacheStatus = "Waiting for available memory";
                return;
            end
            if (not nEstimate or nEstimate <= _nImageBudget - nUsed) then
                local oQuiet = wx.wxLogNull();
                local oBitmap = wx.wxBitmap(pFile, wx.wxBITMAP_TYPE_ANY);
                oQuiet:delete();
                if (not oBitmap:IsOk()) then _nPrecacheFailed = _nPrecacheFailed + 1; end
                if (oBitmap:IsOk() and oBitmap:GetWidth() * oBitmap:GetHeight() * 4 <= _nImageBudget - nUsed) then
                    _tImages[pFile] = {bitmap = oBitmap, stamp = imageStamp(pFile), use = 0};
                else oBitmap:delete(); end
                _sPrecacheStatus = "Loading";
                return;
            end
        end
    end
end

--[[!
@fqxn CFS.Modules.Forge.Functions.PrecacheImages
@desc Completes the configured preload before editing resumes. The progress callback may service the UI; rendering and cache reconfiguration are blocked during the pass. Stops if the memory reserve is reached.
@param function fProgress Receives current cache state after each bounded discovery/decode step.
!]]
function Forge.PrecacheImages(fProgress)
    if (not _bImagePrecache or _bDrawBusy) then return; end
    _bDrawBusy, _bImagePrecacheLoading = true, true;
    local bOK, sError = xpcall(function()
        while (true) do
            preloadImage(true);
            local tState = Forge.GetImageCacheState();
            if (fProgress) then fProgress(tState); end
            if (tState.finished or tState.status == "Waiting for available memory") then break; end
        end
    end, debug.traceback);
    _bDrawBusy, _bImagePrecacheLoading = false, false;
    if (bOK and Forge.GetImageCacheState().finished and _sPrecacheStatus ~= "Budget reached") then _sPrecacheStatus = "Finished within budget"; end
    assert(bOK, sError);
end

--[[!
@fqxn CFS.Modules.Forge.Functions.IsImagePrecacheLoading
@desc Reports whether the modal preload is servicing UI events, so the main timer can defer other work.
!]]
function Forge.IsImagePrecacheLoading()
    return _bImagePrecacheLoading;
end

--[[!
@fqxn CFS.Modules.Forge.Private.Functions.checkImages
@desc Checks cached image signatures at the monitoring interval and requests redraw when artwork changes.
@vis private
!]]
local function checkImages()
    if (_nImageCheck > #_tImageChecks) then
        if (_oAssetClock:Time() < PROCSYS_LIVE_FILE_REPO_TIMER_INTERVAL) then return; end
        _oAssetClock:Start();
        _tImageChecks, _nImageCheck = {}, 1;
        for pFile in pairs(_tImages) do _tImageChecks[#_tImageChecks + 1] = pFile; end
    end
    --Spread file checks across timer turns instead of statting a whole precached set at once.
    for nCheck = 1, 8 do
        local pFile = _tImageChecks[_nImageCheck];
        if (not pFile) then break; end
        _nImageCheck = _nImageCheck + 1;
        local tImage = _tImages[pFile];
        if (tImage and imageStamp(pFile) ~= tImage.stamp) then
            releaseImage(pFile);
            _nPrecacheFile = 1;
            Forge.RequestCardRedraw();
        end
    end
end

--[[!
@fqxn CFS.Modules.Forge.Functions.DrawImage
@pulsarlua function Forge.DrawImage
@desc Draws an image onto the active card render target.

<p>
  Loads (or retrieves from cache) an image from the active resource root and draws it
  into the current card draw context. This function is primarily intended for use by
  CardSet <code>Draw</code> scripts, but may also be used internally by the Forge.
</p>

<h3>Behavior</h3>
<ul>
  <li>Resolves the image path relative to the active resource root.</li>
  <li>Sanitizes the provided path to prevent invalid or unsafe access.</li>
  <li>Caches image handles to avoid redundant loads across draw calls.</li>
  <li>Draws the image using alpha blending.</li>
</ul>

<h3>Notes</h3>
<ul>
  <li>This function must be called from within an active card draw pass.</li>
  <li>Images are drawn into the card image layer, not the utility overlay layer.</li>
  <li>Repeated calls with the same image path reuse cached image handles.</li>
</ul>

@param string sPath Image path relative to the active resource root.
@param number nX Horizontal card-space position.
@param number nY Vertical card-space position.
@param number nWidth Optional draw width; defaults to the native image width.
@param number nHeight Optional draw height; defaults to the native image height.
@param number nAngle Optional clockwise rotation in degrees around the drawn rectangle's center; defaults to zero. X/Y still identify the unrotated top-left corner. The full canvas, including transparent padding, rotates without changing the source image. Graphics state is restored after drawing errors. Preview and PNG export use the same transform.
@ret void none No values returned.

@ex
-- Draw an image asset onto the card at a fixed position
local pOgre = "Images/Ogre.png";
Forge.DrawImage(pOgre, 100, 100, 32, 32);
-- Rotate a transparent square needle clockwise around its center at (730, 613).
Forge.DrawImage("Cards/Needle.png", 698, 581, 64, 64, 110);
        !]]
function Forge.DrawImage(sPath, nX, nY, nWidth, nHeight, nAngle)
    assert(_D, "Forge drawing is only available during a render pass.");
    assert(nAngle == nil or (rawtype(nAngle) == "number" and math.abs(nAngle) < math.huge), "Image angle must be finite.");
    local pImage = resolveImage(sPath);

    -- Missing artwork uses the application placeholder in preview and export.
    -- Resolve the requested path first so invalid paths retain their validation.
    if (not wx.wxFileExists(pImage)) then
        pImage = io.normalizepath(APP_PATH.."/Images/Missing.png");
    end

    local tImage = _tImages[pImage];
    local oImage = tImage and tImage.bitmap;

    if (not oImage) then
        assert(wx.wxFileExists(pImage), "Card image does not exist: "..pImage);
        oImage = wx.wxBitmap(pImage, wx.wxBITMAP_TYPE_ANY);
        assert(oImage:IsOk(), "Could not decode card image: "..pImage);
        _tImages[pImage] = {bitmap = oImage, stamp = imageStamp(pImage),};
    end
    _nImageUse = _nImageUse + 1; _tImages[pImage].use = _nImageUse;

    if (nAngle and nAngle ~= 0) then
        local nDrawWidth  = nWidth or oImage:GetWidth();
        local nDrawHeight = nHeight or oImage:GetHeight();
        _D.WithRotation(nX + nDrawWidth / 2, nY + nDrawHeight / 2, nAngle, function()
            _D.DrawImage(oImage, -nDrawWidth / 2, -nDrawHeight / 2, nDrawWidth, nDrawHeight, true);
        end);
    else
        _D.DrawImage(oImage, nX, nY, nWidth, nHeight, true);
    end
end

-- Circular variants follow the source cache lifetime and never alter source artwork.


--[[!
@fqxn CFS.Modules.Forge.Functions.DrawImageCircular
@pulsarlua function Forge.DrawImageCircular
@desc Draws a centered circular portrait during an active render pass. Resolves paths, missing artwork and source bitmaps using the existing image cache. Center-crops the source to a square, preserves its alpha and applies a softly antialiased circular edge. X/Y identify the circle center; diameter changes do not move that center. The optional diameter defaults to the smaller source dimension. One masked bitmap is cached per source record and reused at every draw size; source invalidation also releases its circular variant. Source files and other drawing calls are unchanged. Preview and PNG export use the same bitmap.
@param string sPath Image path relative to the active resource root.
@param number nX Horizontal center of the circle in card-space coordinates.
@param number nY Vertical center of the circle in card-space coordinates.
@param number nDiameter Optional positive finite circle diameter; defaults to the smaller source dimension.
@ret void none No values returned.
@error Requires an active render pass, a valid game-relative path and a positive finite diameter when supplied. Raises an error if image decoding or circular bitmap creation fails.
@ex
-- Keep the portrait centered while changing its size.
Forge.DrawImageCircular("Cards/Portrait.png", 412.5, 350, 500);
!]]
function Forge.DrawImageCircular(sPath, nX, nY, nDiameter)
    assert(_D, "Forge drawing is only available during a render pass.");
    assert(nDiameter == nil or rawtype(nDiameter) == "number" and nDiameter > 0 and nDiameter < math.huge, "Circle diameter must be a positive finite number.");
    local pImage = resolveImage(sPath);

    -- 1. Reuse the same path validation, missing-art fallback and source cache.
    if (not wx.wxFileExists(pImage)) then
        pImage = io.normalizepath(APP_PATH.."/Images/Missing.png");
    end

    local tImage = _tImages[pImage];

    if (not tImage) then
        assert(wx.wxFileExists(pImage), "Card image does not exist: "..pImage);
        local oBitmap = wx.wxBitmap(pImage, wx.wxBITMAP_TYPE_ANY);
        assert(oBitmap:IsOk(), "Could not decode card image: "..pImage);
        tImage = {bitmap = oBitmap, stamp = imageStamp(pImage),};
        _tImages[pImage] = tImage;
    end
    _nImageUse = _nImageUse + 1; tImage.use = _nImageUse;

    local oBitmap = _tCircularImages[tImage];

    if (not oBitmap) then
        local oImage = tImage.bitmap:ConvertToImage();
        local oSquare;
        local bOK, vError = xpcall(function()
            -- 2. Crop equally from opposite sides instead of stretching the portrait.
            local nSize = math.min(oImage:GetWidth(), oImage:GetHeight());
            oSquare = oImage:GetSubImage(wx.wxRect(floor((oImage:GetWidth() - nSize) / 2), floor((oImage:GetHeight() - nSize) / 2), nSize, nSize));
            if (not oSquare:HasAlpha()) then oSquare:InitAlpha(); end

            -- 3. Multiply existing alpha by circular coverage, retaining source holes.
            local sAlpha    = oSquare:GetAlpha();
            local nRadius   = nSize / 2;
            local tRows     = {};

            for nY = 0, nSize - 1 do
                local tAlpha = {};
                local nDY    = nY + 0.5 - nRadius;

                for nX = 0, nSize - 1 do
                    local nDX       = nX + 0.5 - nRadius;
                    local nCoverage = math.max(0, math.min(1, nRadius + 0.5 - math.sqrt(nDX * nDX + nDY * nDY)));
                    tAlpha[nX + 1]  = string.char(floor(sAlpha:byte(nY * nSize + nX + 1) * nCoverage + 0.5));
                end

                tRows[nY + 1] = table.concat(tAlpha);
            end

            oSquare:SetAlpha(table.concat(tRows));
            oBitmap = wx.wxBitmap(oSquare);
            assert(oBitmap:IsOk(), "Could not create circular card image: "..pImage);
        end, debug.traceback);
        if (oSquare) then oSquare:delete(); end
        oImage:delete();
        assert(bOK, vError);
        _tCircularImages[tImage] = oBitmap;
    end

    -- 4. Translate the shared center only at the final bitmap draw.
    local nSize = nDiameter or oBitmap:GetWidth();
    _D.DrawImage(oBitmap, nX - nSize / 2, nY - nSize / 2, nSize, nSize, true);
end


-- Oval variants share source-cache lifetime; each source keeps at most 16 crop ratios.


--[[!
@fqxn CFS.Modules.Forge.Functions.DrawImageOval
@pulsarlua function Forge.DrawImageOval
@desc Draws a centered oval portrait during an active render pass. Center-crops the source to the requested width-to-height ratio, rounded to whole source pixels, instead of stretching its contents. Multiplies existing alpha by an antialiased ellipse mask without altering source files. X/Y identify the oval center. Uses existing game-relative path validation, source caching, missing-art fallback and file invalidation. Masked bitmaps are cached by source crop dimensions, with at most 16 ratios per source; repeated sizes with the same crop reuse a bitmap. Preview and PNG export use the same draw path. Existing rectangular and circular drawing functions are unchanged.
@param string sPath Image path relative to the active resource root.
@param number nX Horizontal center in card-space coordinates.
@param number nY Vertical center in card-space coordinates.
@param number nWidth Positive finite oval width in card-space coordinates.
@param number nHeight Positive finite oval height in card-space coordinates.
@ret void none No values returned.
@error Requires an active render pass, a valid game-relative path and positive finite dimensions. Image decoding or oval bitmap creation failures raise an error.
@ex
-- Width and height change independently while the portrait stays centered.
Forge.DrawImageOval("Cards/Portrait.png", 412.5, 350, 320, 400);
!]]
function Forge.DrawImageOval(sPath, nX, nY, nWidth, nHeight)
    assert(_D, "Forge drawing is only available during a render pass.");
    assert(rawtype(nWidth) == "number" and nWidth > 0 and nWidth < math.huge, "Oval width must be a positive finite number.");
    assert(rawtype(nHeight) == "number" and nHeight > 0 and nHeight < math.huge, "Oval height must be a positive finite number.");
    local pImage = resolveImage(sPath);

    -- 1. Share source bitmaps and the normal missing-art behavior with DrawImage.
    if (not wx.wxFileExists(pImage)) then
        pImage = io.normalizepath(APP_PATH.."/Images/Missing.png");
    end

    local tImage = _tImages[pImage];

    if (not tImage) then
        assert(wx.wxFileExists(pImage), "Card image does not exist: "..pImage);
        local oBitmap = wx.wxBitmap(pImage, wx.wxBITMAP_TYPE_ANY);
        assert(oBitmap:IsOk(), "Could not decode card image: "..pImage);
        tImage = {bitmap = oBitmap, stamp = imageStamp(pImage),};
        _tImages[pImage] = tImage;
    end
    _nImageUse = _nImageUse + 1; tImage.use = _nImageUse;

    -- 2. Compute the largest centered source crop matching the requested ratio.
    local nSourceWidth  = tImage.bitmap:GetWidth();
    local nSourceHeight = tImage.bitmap:GetHeight();
    local nRatio        = nWidth / nHeight;
    local nCropWidth    = math.max(1, math.min(nSourceWidth, floor(nSourceHeight * nRatio + 0.5)));
    local nCropHeight   = math.max(1, math.min(nSourceHeight, floor(nSourceWidth / nRatio + 0.5)));
    local sKey          = tostring(nCropWidth)..":"..tostring(nCropHeight);
    local tVariants     = _tOvalImages[tImage];

    if (not tVariants or tVariants.count >= 16 and not tVariants[sKey]) then
        if (tVariants) then _tRetiredVariants[#_tRetiredVariants + 1] = tVariants; end
        tVariants = {count = 0};
        _tOvalImages[tImage] = tVariants;
    end

    local oBitmap = tVariants[sKey];

    if (not oBitmap) then
        local oImage = tImage.bitmap:ConvertToImage();
        local oCrop;
        local bOK, vError = xpcall(function()
            oCrop = oImage:GetSubImage(wx.wxRect(floor((nSourceWidth - nCropWidth) / 2), floor((nSourceHeight - nCropHeight) / 2), nCropWidth, nCropHeight));
            if (not oCrop:HasAlpha()) then oCrop:InitAlpha(); end

            -- 3. Preserve source transparency inside the ellipse and soften its edge.
            local sAlpha    = oCrop:GetAlpha();
            local nRadiusX  = nCropWidth / 2;
            local nRadiusY  = nCropHeight / 2;
            local nEdge     = math.min(nRadiusX, nRadiusY);
            local tRows     = {};

            for nY = 0, nCropHeight - 1 do
                local tAlpha = {};
                local nDY    = (nY + 0.5 - nRadiusY) / nRadiusY;

                for nX = 0, nCropWidth - 1 do
                    local nDX       = (nX + 0.5 - nRadiusX) / nRadiusX;
                    local nCoverage = math.max(0, math.min(1, 0.5 + (1 - math.sqrt(nDX * nDX + nDY * nDY)) * nEdge));
                    tAlpha[nX + 1]  = string.char(floor(sAlpha:byte(nY * nCropWidth + nX + 1) * nCoverage + 0.5));
                end

                tRows[nY + 1] = table.concat(tAlpha);
            end

            oCrop:SetAlpha(table.concat(tRows));
            oBitmap = wx.wxBitmap(oCrop);
            assert(oBitmap:IsOk(), "Could not create oval card image: "..pImage);
        end, debug.traceback);
        if (oCrop) then oCrop:delete(); end
        oImage:delete();
        assert(bOK, vError);
        tVariants[sKey] = oBitmap;
        tVariants.count = tVariants.count + 1;
    end

    -- 4. Draw around the shared center; source cropping keeps portrait proportions.
    _D.DrawImage(oBitmap, nX - nWidth / 2, nY - nHeight / 2, nWidth, nHeight, true);
end


-- Rectangular cover crops follow source-cache lifetime; each source retains 16 ratios.


--[[!
@fqxn CFS.Modules.Forge.Functions.DrawImageCropped
@pulsarlua function Forge.DrawImageCropped
@desc Draws an image centered in a rectangular window without stretching its contents. Center-crops the source to the requested width-to-height ratio, rounded to whole source pixels, then draws that crop at the supplied size. X/Y locate the destination center. Source transparency is retained; this function does not add rounded corners or a frame mask. Uses existing game-relative path checks, source caching, missing-art fallback and file invalidation. Crop bitmaps are reused by source crop dimensions, with at most 16 ratios per source. Preview and PNG export share this draw path. Source artwork and other drawing functions are unchanged.
@param string sPath Image path relative to the active resource root.
@param number nX Horizontal center of the destination window in card-space coordinates.
@param number nY Vertical center of the destination window in card-space coordinates.
@param number nWidth Positive finite destination width.
@param number nHeight Positive finite destination height.
@ret void none No values returned.
@error Requires an active render pass, a valid game-relative path and positive finite dimensions. Image decoding or crop bitmap creation failures raise an error.
@ex
Forge.DrawImageCropped("Cards/Structure/Base/Land/Ashpoint.png", 485, 330, 460, 300);
!]]
function Forge.DrawImageCropped(sPath, nX, nY, nWidth, nHeight)
    assert(_D, "Forge drawing is only available during a render pass.");
    assert(rawtype(nWidth) == "number" and nWidth > 0 and nWidth < math.huge, "Cropped image width must be a positive finite number.");
    assert(rawtype(nHeight) == "number" and nHeight > 0 and nHeight < math.huge, "Cropped image height must be a positive finite number.");
    local pImage = resolveImage(sPath);

    -- 1. Share normal source loading and missing-art behavior with DrawImage.
    if (not wx.wxFileExists(pImage)) then
        pImage = io.normalizepath(APP_PATH.."/Images/Missing.png");
    end
    local tImage = _tImages[pImage];

    if (not tImage) then
        assert(wx.wxFileExists(pImage), "Card image does not exist: "..pImage);
        local oBitmap = wx.wxBitmap(pImage, wx.wxBITMAP_TYPE_ANY);
        assert(oBitmap:IsOk(), "Could not decode card image: "..pImage);
        tImage = {bitmap = oBitmap, stamp = imageStamp(pImage),};
        _tImages[pImage] = tImage;
    end
    _nImageUse = _nImageUse + 1; tImage.use = _nImageUse;

    -- 2. Keep the largest centered crop matching the destination proportions.
    local nSourceWidth  = tImage.bitmap:GetWidth();
    local nSourceHeight = tImage.bitmap:GetHeight();
    local nRatio        = nWidth / nHeight;
    local nCropWidth    = math.max(1, math.min(nSourceWidth, floor(nSourceHeight * nRatio + 0.5)));
    local nCropHeight   = math.max(1, math.min(nSourceHeight, floor(nSourceWidth / nRatio + 0.5)));
    local sKey          = tostring(nCropWidth)..":"..tostring(nCropHeight);
    local tVariants     = _tCroppedImages[tImage];

    if (not tVariants or tVariants.count >= 16 and not tVariants[sKey]) then
        if (tVariants) then _tRetiredVariants[#_tRetiredVariants + 1] = tVariants; end
        tVariants = {count = 0};
        _tCroppedImages[tImage] = tVariants;
    end
    local oBitmap = tVariants[sKey];

    if (not oBitmap) then
        local oImage = tImage.bitmap:ConvertToImage();
        local oCrop;
        local bOK, vError = xpcall(function()
            -- 3. Cropping preserves original pixel data and existing transparency.
            oCrop = oImage:GetSubImage(wx.wxRect(floor((nSourceWidth - nCropWidth) / 2), floor((nSourceHeight - nCropHeight) / 2), nCropWidth, nCropHeight));
            oBitmap = wx.wxBitmap(oCrop);
            assert(oBitmap:IsOk(), "Could not create cropped card image: "..pImage);
        end, debug.traceback);
        if (oCrop) then oCrop:delete(); end
        oImage:delete();
        assert(bOK, vError);
        tVariants[sKey] = oBitmap;
        tVariants.count = tVariants.count + 1;
    end

    -- 4. Translate the shared center only at the final bitmap draw.
    _D.DrawImage(oBitmap, nX - nWidth / 2, nY - nHeight / 2, nWidth, nHeight, true);
end


-- Experimental image tinting is isolated here; existing DrawImage calls are unchanged.
-- Weak source keys release variants after normal image invalidation or game/set changes.


--[[!
@fqxn CFS.Modules.Forge.Private.Functions.selectiveTintWeight
@desc Returns a soft HSV selection weight for a source RGB triplet. Neutral pixels and colors outside the selected hue range receive zero weight.
@param number nR Source red byte.
@param number nG Source green byte.
@param number nB Source blue byte.
@param table tSelection Validated Hue, Range, Feather and Saturation values.
@ret number nWeight Selection coverage from zero through one.
@vis private
!]]
local function selectiveTintWeight(nR, nG, nB, tSelection)
    local nMax, nMin = math.max(nR, nG, nB), math.min(nR, nG, nB);
    local nDelta = nMax - nMin;
    if (nMax == 0 or nDelta == 0) then return 0; end
    local nSaturation = nDelta / nMax;
    if (nSaturation <= tSelection.Saturation) then return 0; end
    local nHue;
    if (nMax == nR) then nHue = 60 * ((nG - nB) / nDelta % 6);
    elseif (nMax == nG) then nHue = 60 * ((nB - nR) / nDelta + 2);
    else nHue = 60 * ((nR - nG) / nDelta + 4); end
    local nDistance = math.abs((nHue - tSelection.Hue + 180) % 360 - 180);
    local nHueWeight = 1;
    if (nDistance > tSelection.Range) then
        if (tSelection.Feather == 0) then return 0; end
        nHueWeight = math.max(0, 1 - (nDistance - tSelection.Range) / tSelection.Feather);
    end
    nHueWeight = nHueWeight * nHueWeight * (3 - 2 * nHueWeight);
    local nSaturationWeight = math.min(1, (nSaturation - tSelection.Saturation) / 0.15);
    nSaturationWeight = nSaturationWeight * nSaturationWeight * (3 - 2 * nSaturationWeight);
    return nHueWeight * nSaturationWeight;
end

--[[!
@fqxn CFS.Modules.Forge.Functions.DrawImageTinted
@pulsarlua function Forge.DrawImageTinted
@desc Draws an image with multiplicative RGBA tinting during an active render pass. Optional selective mode replaces the hue/saturation of matching source pixels while retaining HSV brightness, texture and unselected RGB/alpha. Pass true for amber (Hue=40, Range=20, Feather=10, Saturation=0.2), or a table overriding those fields. Hue and Range/Feather are degrees; Saturation is 0..1 with a soft 0.15 transition above the threshold. Tint RGB supplies the replacement hue/saturation; black produces black. Tint alpha affects only the selection. Selection parameters are included in the existing variant cache key. Each source RGB channel is multiplied by the matching tint channel divided by 255; source alpha is multiplied by tint alpha. In whole-image mode, white with full opacity preserves the image. Uses the same relative path checks and missing-art fallback as DrawImage. Source artwork is never modified. Tinted bitmaps are cached separately, with at most 64 variants per cached source; normal source invalidation discards its variants. Preview and PNG export use the same draw function.
@param string sPath Image path relative to the active resource root.
@param number nX Horizontal card-space position.
@param number nY Vertical card-space position.
@param number nWidth Draw width, or nil for native width.
@param number nHeight Draw height, or nil for native height.
@param wxColour oTint Native color, such as Color.RGBA(255, 80, 80, 255).
@param boolean|table vSelective Optional; nil/false retains whole-image multiplication, true selects amber, or use {Hue=40, Range=20, Feather=10, Saturation=0.2}.
@ret void none No values returned.

@example
Forge.DrawImageTinted("Images/Icon.png", 10, 10, 64, 64, Color.RGBA(255, 80, 80, 255));
--Recolor only amber while retaining neutral steel.
Forge.DrawImageTinted("Images/Frame.png", 10, 10, 300, 100, Color.RGBA(100, 155, 255, 255), true);
!]]
function Forge.DrawImageTinted(sPath, nX, nY, nWidth, nHeight, oTint, vSelective)
    assert(_D, "Forge drawing is only available during a render pass.");
    assert(wxlua.type(oTint) == "wxColour" and oTint:IsOk(), "Image tint must be a valid native color.");
    local pImage = resolveImage(sPath);

    if (not wx.wxFileExists(pImage)) then
        pImage = io.normalizepath(APP_PATH.."/Images/Missing.png");
    end

    local tImage = _tImages[pImage];

    if (not tImage) then
        assert(wx.wxFileExists(pImage), "Card image does not exist: "..pImage);
        local oBitmap = wx.wxBitmap(pImage, wx.wxBITMAP_TYPE_ANY);
        assert(oBitmap:IsOk(), "Could not decode card image: "..pImage);
        tImage = {bitmap = oBitmap, stamp = imageStamp(pImage),};
        _tImages[pImage] = tImage;
    end
    _nImageUse = _nImageUse + 1; tImage.use = _nImageUse;

    local nRed, nGreen, nBlue, nAlpha = oTint:Red(), oTint:Green(), oTint:Blue(), oTint:Alpha();
    local tSelection;
    if (vSelective ~= nil and vSelective ~= false) then
        assert(vSelective == true or rawtype(vSelective) == "table", "Selective tint must be true, false, nil or a selection table.");
        local tInput = vSelective == true and {} or vSelective;
        tSelection = {};
        for sField, tLimits in pairs({Hue = {40, 0, 360}, Range = {20, 0, 180}, Feather = {10, 0, 180}, Saturation = {0.2, 0, 1}}) do
            local nValue = tInput[sField];
            if (nValue == nil) then nValue = tLimits[1]; end
            assert(rawtype(nValue) == "number" and nValue >= tLimits[2] and nValue <= tLimits[3], "Invalid selective tint "..sField..".");
            tSelection[sField] = nValue;
        end
    end
    local sKey = string.char(nRed, nGreen, nBlue, nAlpha);
    if (tSelection) then
        sKey = sKey..":"..table.concat({tSelection.Hue, tSelection.Range, tSelection.Feather, tSelection.Saturation}, ":");
    end
    local tVariants = _tTintedImages[tImage];

    if (not tVariants or tVariants.count >= 64 and not tVariants[sKey]) then
        if (tVariants) then _tRetiredVariants[#_tRetiredVariants + 1] = tVariants; end
        tVariants = {count = 0};
        _tTintedImages[tImage] = tVariants;
    end

    local oBitmap = tVariants[sKey];

    if (not oBitmap) then
        local oImage = tImage.bitmap:ConvertToImage();
        local bOK, vError = xpcall(function()
            -- InitAlpha also converts a color-key mask to alpha before RGB changes.
            if (not oImage:HasAlpha()) then oImage:InitAlpha(); end
            if (tSelection) then
                local nPeak = math.max(nRed, nGreen, nBlue);
                local nColors = 0;
                local tWeights = {};
                local tColors = setmetatable({}, {
                    __index = function(t, sRGB)
                        local nR, nG, nB = sRGB:byte(1, 3);
                        local nWeight = selectiveTintWeight(nR, nG, nB, tSelection);
                        local sTint = sRGB;
                        if (nWeight > 0) then
                            local nValue = math.max(nR, nG, nB);
                            local nFactor = nPeak > 0 and nValue / nPeak or 0;
                            sTint = string.char(
                                floor(nR + (nRed * nFactor - nR) * nWeight + 0.5),
                                floor(nG + (nGreen * nFactor - nG) * nWeight + 0.5),
                                floor(nB + (nBlue * nFactor - nB) * nWeight + 0.5)
                            );
                        end
                        if (nColors < 4096) then
                            rawset(t, sRGB, sTint);
                            tWeights[sRGB] = nWeight;
                            nColors = nColors + 1;
                        end
                        return sTint;
                    end,
                });
                local sSourceRGB = oImage:GetData();
                local sTintedRGB = sSourceRGB:gsub("...", tColors);
                oImage:SetData(sTintedRGB);
                --Opacity changes apply only to the selected material; neutral steel keeps its alpha.
                if (nAlpha ~= 255) then
                    local nPixel = 0;
                    local sAlpha = oImage:GetAlpha():gsub(".", function(sByte)
                        local nStart = nPixel * 3 + 1;
                        nPixel = nPixel + 1;
                        local sRGB = sSourceRGB:sub(nStart, nStart + 2);
                        local nWeight = tWeights[sRGB];
                        if (nWeight == nil) then nWeight = selectiveTintWeight(sRGB:byte(1), sRGB:byte(2), sRGB:byte(3), tSelection); end
                        return string.char(floor(sByte:byte() * (1 + (nAlpha / 255 - 1) * nWeight) + 0.5));
                    end);
                    oImage:SetAlpha(sAlpha);
                end
            else
                local tRed, tGreen, tBlue, tAlpha = {}, {}, {}, {};

                for nByte = 0, 255 do
                    local sByte = string.char(nByte);
                    tRed[sByte] = string.char(floor(nByte * nRed / 255));
                    tGreen[sByte] = string.char(floor(nByte * nGreen / 255));
                    tBlue[sByte] = string.char(floor(nByte * nBlue / 255));
                    tAlpha[sByte] = string.char(floor(nByte * nAlpha / 255));
                end

                --PNG icons reuse many RGB triplets. Table substitution avoids a Lua callback
                --and three concatenations for every repeated pixel. Bound the per-tint lookup.
                local nColors = 0;
                local tColors = setmetatable({}, {
                    __index = function(t, sRGB)
                        local sTint = tRed[sRGB:sub(1, 1)]..tGreen[sRGB:sub(2, 2)]..tBlue[sRGB:sub(3, 3)];
                        if (nColors < 4096) then
                            rawset(t, sRGB, sTint);
                            nColors = nColors + 1;
                        end
                        return sTint;
                    end,
                });
                local sRGB = oImage:GetData():gsub("...", tColors);
                local sAlpha = oImage:GetAlpha():gsub(".", tAlpha);
                oImage:SetData(sRGB);
                oImage:SetAlpha(sAlpha);
            end
            oBitmap = wx.wxBitmap(oImage);
            assert(oBitmap:IsOk(), "Could not create tinted card image: "..pImage);
        end, debug.traceback);
        oImage:delete();
        assert(bOK, vError);
        tVariants[sKey] = oBitmap;
        tVariants.count = tVariants.count + 1;
    end

    _D.DrawImage(oBitmap, nX, nY, nWidth, nHeight, true);
end

--[[!
@fqxn CFS.Modules.Forge.Functions.DrawRectangle
@pulsarlua function Forge.DrawRectangle
@desc Draws a rectangle through the current native drawing context; requires an active render pass.
@param number nX Left position in card-space coordinates.
@param number nY Top position in card-space coordinates.
@param number nWidth Rectangle width.
@param number nHeight Rectangle height.
@param wxColour|number oFill Native fill color or packed RGBA value.
@ret void none No values returned.

!]]
function Forge.DrawRectangle(...)
    assert(_D, "Forge drawing is only available during a render pass.");
    return _D.DrawRectangle(...);
end

--[[!
@fqxn CFS.Modules.Forge.Functions.DrawOverlay
@pulsarlua function Forge.DrawOverlay
@desc Draws print safety regions onto a preview DC only. Never modifies card surfaces or drawing callbacks. The caller draws guides afterward.
@param any oDC Preview drawing context.
@param table tProfile Validated print overlay profile in upload-image pixels.
@param table tView Preview x, y, width and height.
@param number nWidth Native card width.
@param number nHeight Native card height.
@param number nOpacity Preview opacity from 0 to 100; 100 preserves the original appearance.
@ret boolean bDrawn False when image dimensions do not match.
!]]
function Forge.DrawOverlay(oDC, tProfile, tView, nWidth, nHeight, nOpacity)
    nOpacity = math.max(0, math.min(100, nOpacity or 100)) / 100;
    if (nOpacity == 0) then return true; end
    if (not require("PrintOverlays").matches(tProfile, nWidth, nHeight)) then return false; end
    local oGC = assert(wx.wxGraphicsContext.Create(oDC), "Could not create print overlay graphics context.");
    local tResources = {};
    local bOK, sError = xpcall(function()
        -- Map to the actual bitmap rectangle, including its integer preview rounding.
        oGC:Translate(tView.x, tView.y);
        oGC:Scale(tView.width / nWidth, tView.height / nHeight);
        local function outline(tCommands)
            local oPath = oGC:CreatePath();
            tResources[#tResources + 1] = oPath;
            for _, tCommand in ipairs(tCommands) do
                local sCommand = tCommand[1];
                if (sCommand == "M") then oPath:MoveToPoint(tCommand[2], tCommand[3]);
                elseif (sCommand == "L") then oPath:AddLineToPoint(tCommand[2], tCommand[3]);
                elseif (sCommand == "C") then oPath:AddCurveToPoint(table.unpack(tCommand, 2, 7));
                elseif (sCommand == "Z") then oPath:CloseSubpath();
                elseif (sCommand == "R") then oPath:AddRoundedRectangle(table.unpack(tCommand, 2, 6));
                elseif (sCommand == "E") then oPath:AddEllipse(table.unpack(tCommand, 2, 5)); end
            end
            return oPath;
        end
        local oTrim = outline(tProfile.Trim);
        local oSafe = outline(tProfile.Safe);
        local oBleed = outline({{"R", 0, 0, nWidth, nHeight, 0}});
        oBleed:AddPath(oTrim);
        local oMargin = outline(tProfile.Trim);
        oMargin:AddPath(oSafe);
        local function brush(nRed, nGreen, nBlue, nAlpha)
            local oBrush = wx.wxBrush(wx.wxColour(nRed, nGreen, nBlue, math.floor(nAlpha * nOpacity + 0.5)));
            tResources[#tResources + 1] = oBrush;
            oGC:SetBrush(oBrush);
        end
        brush(235, 55, 65, 75);
        oGC:FillPath(oBleed, wx.wxODDEVEN_RULE);
        brush(255, 185, 30, 65);
        oGC:FillPath(oMargin, wx.wxODDEVEN_RULE);
        local nPenWidth = math.max(nWidth / tView.width, nHeight / tView.height);
        for _, tLine in ipairs({{oTrim, 235, 55, 65}, {oSafe, 20, 175, 235}}) do
            local oPen = wx.wxPen(wx.wxColour(tLine[2], tLine[3], tLine[4], math.floor(220 * nOpacity + 0.5)), 1, wx.wxPENSTYLE_SOLID);
            tResources[#tResources + 1] = oPen;
            -- wxPen widths are integers; retain a visible line at reduced preview scales.
            oPen:SetWidth(math.max(1, math.floor(nPenWidth + 0.5)));
            oGC:SetPen(oPen);
            oGC:StrokePath(tLine[1]);
        end
    end, debug.traceback);
    -- Destruction flushes graphics commands before the caller's ordinary DC guides.
    oGC:delete();
    for nIndex = #tResources, 1, -1 do tResources[nIndex]:delete(); end
    assert(bOK, sError);
    return true;
end

--[[!
@fqxn CFS.Modules.Forge.Functions.GetOutputInfo
@pulsarlua function Forge.GetOutputInfo
@desc Returns native card width and height.
@ret table tInfo Native card dimensions in the numeric Width and Height fields.

!]]
function Forge.GetOutputInfo()
    return {Width = _nWidth, Height = _nHeight,};
end

--[[!
@fqxn CFS.Modules.Forge.Functions.SetDrawFunction
@pulsarlua function Forge.SetDrawFunction
@desc Installs the front drawing callback and marks the card for redraw.
@param function fDraw Front callback called with the object name, drawing context, and native device context.
@ret void none No values returned.

!]]
function Forge.SetDrawFunction(fDraw)
    assert(rawtype(fDraw) == "function", "Draw must return a function.");
    _fDraw = fDraw;
    Forge.RequestCardRedraw();
end

--[[!
@fqxn CFS.Modules.Forge.Functions.SetDrawBackFunction
@pulsarlua function Forge.SetDrawBackFunction
@desc Installs the back drawing callback and marks the card for redraw.
@param function fDraw Back callback called with the object name, drawing context, and native device context.
@ret void none No values returned.

!]]
function Forge.SetDrawBackFunction(fDraw)
    assert(rawtype(fDraw) == "function", "DrawBack must return a function.");
    _fDrawBack = fDraw;
    Forge.RequestCardRedraw();
end

--[[!
@fqxn CFS.Modules.Forge.Functions.SetActiveRow
@pulsarlua function Forge.SetActiveRow
@desc Sets the active render row and requests a card redraw.
@param table tRow Row data to use for subsequent rendering; nil clears the active row.
@param boolean bSilent True changes temporary render context without invalidating the preview.
@ret void none No values returned.

!]]
function Forge.SetActiveRow(tRow, bSilent)
    _tActiveRow = tRow;
    if (not bSilent) then Forge.RequestCardRedraw(); end
end

--[[!
@fqxn CFS.Modules.Forge.Functions.GetActiveRow
@desc Returns the current render row for temporary context restoration.
!]]
function Forge.GetActiveRow()
    return _tActiveRow;
end

--[[!
@fqxn CFS.Modules.Forge.Functions.SetPreviewRenderer
@desc Installs the live composition callback for timer previews only. ExportPNG always invokes exactly one card callback. A nil callback restores ordinary single-card previews.
@param function fRenderer Callback receiving a function that draws one card into the current surface.
!]]
function Forge.SetPreviewRenderer(fRenderer)
    _fPreviewRenderer = fRenderer;
    Forge.RequestCardRedraw();
end

--[[!
@fqxn CFS.Modules.Forge.Functions.SetActiveCardSet
@pulsarlua function Forge.SetActiveCardSet
@desc Loads card dimensions and this set's precache settings. A set switch clears cached images; metadata refresh can preserve images when settings are unchanged. Selects the front and requests redraw.
@param CardSet oCardSet Card set supplying the native card width and height.
@param boolean bPreserveImages Preserve cached images during a same-set metadata refresh.
@ret void none No values returned.

!]]
function Forge.SetActiveCardSet(oCardSet, bPreserveImages)
    _nWidth, _nHeight = oCardSet.GetCardWidth(), oCardSet.GetCardHeight();
    assert(_nWidth > 0 and _nHeight > 0, "Invalid card dimensions.");
    if (not bPreserveImages) then trimImageCache(0); _sImageSettings = nil; end
    _tImageChecks, _nImageCheck = {}, 1;
    local tSettings = Forge.GetImagePrecacheSettings();
    Forge.ConfigureImagePrecache(tSettings.enabled, tSettings.gb, tSettings.folders);
    _oBitmap = nil;
    _bDrawBack = false;
    Forge.RequestCardRedraw();
end

--[[!
@fqxn CFS.Modules.Forge.Functions.SetFace
@pulsarlua function Forge.SetFace
@desc Selects front or back and requests redraw when the face changes.
@param string sFace Card face: "front" or "back".
@ret void none No values returned.

!]]
function Forge.SetFace(sFace)
    assert(sFace == "front" or sFace == "back", "Unknown card face.");
    local bBack = sFace == "back";
    if (_bDrawBack ~= bBack) then
        _bDrawBack = bBack;
        Forge.RequestCardRedraw();
    end
end

--[[!
@fqxn CFS.Modules.Forge.Functions.SetDrawEnabled
@pulsarlua function Forge.SetDrawEnabled
@desc Blocks or permits timer-driven preview drawing.
@param boolean bEnabled True permits timer-driven preview drawing; false blocks it.
@ret void none No values returned.

!]]
function Forge.SetDrawEnabled(bEnabled)
    _bDrawBlocked = not bEnabled;
end

--[[!
@fqxn CFS.Modules.Forge.Functions.RequestCardRedraw
@pulsarlua function Forge.RequestCardRedraw
@desc Marks card pixels and the surrounding canvas dirty.
@ret void none No values returned.

!]]
function Forge.RequestCardRedraw()
    _bRedrawCard, _bRedrawCanvas = true, true;
end

--[[!
@fqxn CFS.Modules.Forge.Functions.RequestUtilRedraw
@pulsarlua function Forge.RequestUtilRedraw
@desc Marks utility guides and the surrounding canvas dirty.
@ret void none No values returned.

!]]
function Forge.RequestUtilRedraw()
    _bRedrawUtil, _bRedrawCanvas = true, true;
end

--[[!
@fqxn CFS.Modules.Forge.Functions.GetBitmap
@pulsarlua function Forge.GetBitmap
@desc Returns the current preview bitmap and its revision number.
@ret wxBitmap|nil oBitmap Current preview bitmap, or nil before a preview exists.
@ret number nRevision Preview revision counter.

!]]
function Forge.GetBitmap()
    return _oBitmap, _nRevision;
end

--[[!
@fqxn CFS.Modules.Forge.Functions.OnTimer
@pulsarlua function Forge.OnTimer
@desc Checks image changes and renders dirty preview pixels when ready. Releases drawing resources and propagates rendering failures.
@ret boolean bRendered True when a pending canvas update was handled; false when drawing was skipped.

!]]
function Forge.OnTimer()
    if (_bDrawBusy or _bDrawBlocked) then return false; end
    checkImages();
    if (not _bRedrawCanvas) then return false; end
    if ((not _tActiveRow and not _fPreviewRenderer) or not _fDraw) then return false; end
    _bDrawBusy = true;
    local oDC, oGC;
    local bOK, sError = xpcall(function()
        if (_bRedrawCard) then
            local oBitmap = wx.wxBitmap(_nWidth, _nHeight, 32);
            oDC = wx.wxMemoryDC();
            oDC:SelectObject(oBitmap);
            -- Card Canvas is a preview-only clear color; export retains its own background.
            local sCanvasColor = INIFile.GetValue(FS.AppCFG, "Settings", "ForgeCanvasColor");

            if (not sCanvasColor:match("^#%x%x%x%x%x%x$")) then sCanvasColor = "#FFFFFF"; end
            oDC:SetBackground(wx.wxBrush(wx.wxColour(sCanvasColor)));
            oDC:Clear();
            oGC = assert(wx.wxGraphicsContext.Create(oDC), "Could not create WX graphics context.");
            _D, _Object, _InternalDC = drawingContext(oGC, oDC), "Card", oDC;
            local fDraw = _bDrawBack and _fDrawBack or _fDraw;
            assert(fDraw, "No draw function for this card face.");
            local function fDrawCard()
                oGC:PushState();
                _D = drawingContext(oGC, oDC);
                local bDrawOK, sDrawError = xpcall(function() fDraw(_Object, _D, _InternalDC); end, debug.traceback);
                oGC:PopState();
                assert(bDrawOK, sDrawError);
            end
            if (_fPreviewRenderer) then _fPreviewRenderer(fDrawCard); else fDrawCard(); end
            oGC:delete();
            oGC = nil;
            oDC:SelectObject(wx.wxNullBitmap);
            oDC:delete();
            oDC = nil;
            _oBitmap = oBitmap;
            _nRevision = _nRevision + 1;
        end
    end, debug.traceback);
    _D, _Object, _InternalDC = nil, nil, nil;
    if (oGC) then oGC:delete(); end
    if (oDC) then oDC:SelectObject(wx.wxNullBitmap); oDC:delete(); end
    _bDrawBusy = false;
    trimImageCache(_bImagePrecache and _nImageBudget or math.huge);
    _bRedrawCard, _bRedrawUtil, _bRedrawCanvas = false, false, false;
    assert(bOK, sError);
    return true;
end

-- Export uses the same draw callbacks without replacing the preview bitmap or face.
--[[!
@fqxn CFS.Modules.Forge.Functions.ExportPNG
@pulsarlua function Forge.ExportPNG
@desc Renders a selected face at the requested percentage and writes PNG without replacing preview state; restores drawing context after success or failure.
@param string sFace Card face to render: "front" or "back".
@param string pFile Destination PNG filesystem path.
@param number nPercent Optional export scale percentage; defaults to 100.
@ret void none No values returned.

!]]
function Forge.ExportPNG(sFace, pFile, nPercent)
    assert(sFace == "front" or sFace == "back", "Unknown export face.");
    assert(_tActiveRow and not _bDrawBusy, "No card is ready to export.");
    local fDraw;
    if (sFace == "back") then fDraw = _fDrawBack; else fDraw = _fDraw; end
    assert(fDraw, "No draw function for export face.");
    local oDC, oGC;
    local nWidth, nHeight = require("Exporter").get("PNG").dimensions(_nWidth, _nHeight, nPercent or 100);
    local tContext = {_D, _Object, _InternalDC};
    _bDrawBusy = true;
    local bOK, sError = xpcall(function()
        local oBitmap = wx.wxBitmap(nWidth, nHeight, 32);
        oDC = wx.wxMemoryDC(); oDC:SelectObject(oBitmap); oDC:SetBackground(wx.wxWHITE_BRUSH); oDC:Clear();
        oGC = assert(wx.wxGraphicsContext.Create(oDC), "Could not create export graphics context.");
        oGC:Scale(nWidth / _nWidth, nHeight / _nHeight);
        _D, _Object, _InternalDC = drawingContext(oGC, oDC), "Card", oDC;
        fDraw(_Object, _D, _InternalDC);
        oGC:delete(); oGC = nil; oDC:SelectObject(wx.wxNullBitmap); oDC:delete(); oDC = nil;
        local oImage = oBitmap:ConvertToImage();
        local bSaved = oImage:SaveFile(pFile, wx.wxBITMAP_TYPE_PNG); oImage:delete();
        assert(bSaved, "Could not save PNG image.");
    end, debug.traceback);
    if (oGC) then oGC:delete(); end
    if (oDC) then oDC:SelectObject(wx.wxNullBitmap); oDC:delete(); end
    _D, _Object, _InternalDC = table.unpack(tContext, 1, 3); _bDrawBusy = false;
    trimImageCache(_bImagePrecache and _nImageBudget or math.huge);
    assert(bOK, sError);
end

--[[!
@fqxn CFS.Modules.Forge.Functions.Release
@pulsarlua function Forge.Release
@desc Clears image, row, and bitmap state and resets pending redraw flags.
@ret void none No values returned.

!]]
function Forge.Release()
    trimImageCache(0);
    _bImagePrecache = false; _sImageSettings = nil; _tImageFolders = {}; resetImagePrecache();
    _tImageChecks, _nImageCheck = {}, 1;
    _tImages, _tActiveRow, _oBitmap = {}, nil, nil;
    _fPreviewRenderer = nil;
    _tGraphicsBitmaps = setmetatable({}, {__mode = "k"});
    require("TextEffects").Clear();
    _bRedrawCard, _bRedrawUtil, _bRedrawCanvas = false, false, false;
end
--[[!
@fqxn CFS.Modules.Forge.Functions.DrawText
@pulsarlua function Forge.DrawText
@desc Draws plain text onto the active card render target using a single style.

<p>
  Renders text using the specified FontStyle during the active card draw pass.
  This function is intended for use by CardSet <code>Draw</code> scripts and supports
  optional centering, rotation, and custom wrapping behavior.
</p>

<h3>Behavior</h3>
<ul>
  <li>Uses the specified style from <code>STYLE</code>.</li>
  <li>Optionally centers text around the provided coordinates.</li>
  <li>Supports rotated text via an angle parameter.</li>
  <li>Supports custom line-wrapping through a user-supplied wrapper function.</li>
</ul>

<h3>Notes</h3>
<ul>
  <li>Must be called from within an active card draw pass.</li>
  <li>Text is drawn into the card image layer, not the utility overlay.</li>
  <li>Returns the final draw position and measured size of the last rendered line.</li>
</ul>


@param string  sStyle   Name of the FontStyle to use.
@param number  nRawX    Base X position in card-space coordinates.
@param number  nRawY    Base Y position in card-space coordinates.
@param string  sText    Text to draw.
@param boolean|nil vCenterX Optional horizontal centering flag.
@param boolean|nil vCenterY Optional vertical centering flag.
@param number|nil vAngle   Optional rotation angle (degrees).
@param function|nil vWrap Optional wrapping function.
@param any ... Extra arguments passed as a table to the optional wrapping callback.
@ret number|nil nX Final X position of the last line, or nil when the wrapper supplies no lines.
@ret number|nil nY Final Y position of the last line, or nil when no lines are drawn.
@ret number|nil nWidth Measured width of the last line, or nil when no lines are drawn.
@ret number|nil nHeight Measured height of the last line, or nil when no lines are drawn.

@ex
-- Draw centered title text near the top of the card
Forge.DrawText(
    "TITLE",
    412, 60,
    "Example Card",
    true, true
);
        !]]
Forge.DrawText = function(sStyle, nRawX, nRawY, sText, vCenterX, vCenterY, vAngle, vWrap, ...)
    local fWrap         = rawtype(vWrap)        == "function"   and vWrap       or false;
    local bCenterX      = rawtype(vCenterX)     == "boolean"    and vCenterX    or false;
    local bCenterY      = rawtype(vCenterY)     == "boolean"    and vCenterY    or false;
    local oStyle        = GetFontStyle(sStyle); --TODO add default style as fallback???
    local tLines        = {}; --used for text wrapping
    local nStartOffsetX, nStartOffsetY = 0, 0;

    if (_bAutoUpdateStyle) then --update the style (if requested)
        oStyle.Update();
    end

    local nTotalW, nTotalH, nMinX, nMinY = oStyle.Prep(_D, sText);

    if (fWrap) then
        tLines, nStartOffsetX, nStartOffsetY = fWrap(nTotalW, nTotalH, sText, vAngle, {...});
        ---TODO verify table
    else
        tLines[1] = sText;
    end

    local nLastX, nLastY, nLastWidth, nLastHeight;

    local bFirstLine, nBaseX, nBaseY, nTrueX, nTrueY, nLineYAdjuster;
    local nLinePadding  = 2; --TODO FINISH PUT IN PRI AND ALLOW MUTATE
    local nLineReturn   = nTotalH;
    local nHalfHeight   = nTotalH / 3;

    for nLine, sLine in ipairs(tLines) do
        nLineYAdjuster = nHalfHeight * (nLine - 1);
        bFirstLine = nLine == 1;

        nTotalW, nTotalH, nMinX, nMinY = oStyle.Prep(_D, sLine, true);
        nBaseX = bCenterX and (nRawX - (nTotalW / 2) - nMinX) or nRawX;
        nBaseY = bCenterY and (nRawY - (nTotalH / 2) - nMinY) or nRawY;

        nTrueX = nBaseX + (bFirstLine and nStartOffsetX or 0);
        nTrueY = nBaseY + (bFirstLine and nStartOffsetY or 0) + nLineYAdjuster;

        nLastX      = nTrueX;
        nLastY      = nTrueY;
        nLastWidth  = nTotalW;
        nLastHeight = nTotalH;

        --draw the text
        --oStyle.Draw(_sObject, _D, _InternalDC, floor(nTrueX), floor(nTrueY), sLine, vAngle);
        oStyle.Draw(_Object, _D, _InternalDC, floor(nTrueX), floor(nTrueY), sLine, vAngle);
    end

    return nLastX, nLastY, nLastWidth, nLastHeight;
end
--Named material processors share native font layout and a bounded bitmap cache.
local TextEffects = require("TextEffects");

--[[!
@fqxn CFS.Modules.Forge.Functions.DrawTextEffect
@pulsarlua function Forge.DrawTextEffect
@desc Draws a native UTF-8 font run with a named material effect. Font family, size, weight, italic and letter spacing come from the Style as-is; there is no fitting, shrinking or glyph normalization. Zero letter spacing uses native run shaping; nonzero spacing follows FontStyle's code-point layout. Material replaces Style color, shadow, outline, glow and background. Built-in Stamped adds steel shading, edge bevels and a dark extrusion. Game processors are loaded from FS.Game.Effects in UserEnv and take precedence over built-ins. Changed game source reloads on the next draw. Centering uses the complete run raster including processor padding. Completed runs are cached; effects must be deterministic.
@param string sStyle Existing Style using any installed font.
@param number nX Left edge, or horizontal center when bCenterX is true.
@param number nY Top edge, or vertical center when bCenterY is true.
@param string sText Single-line valid UTF-8 text, at most 4096 bytes.
@param string sEffect Case-sensitive effect name, such as Stamped or a name returned by Scripts/Effects.lua.
@param boolean bCenterX Optional horizontal centering; defaults to false.
@param boolean bCenterY Optional vertical centering; defaults to false.
@ret number nLeft Left edge of the rendered raster.
@ret number nTop Top edge of the rendered raster.
@ret number nWidth Rendered raster width including effect padding.
@ret number nHeight Rendered raster height including effect padding.
@error Requires an active render pass, valid Style/effect, finite coordinates and valid UTF-8 without line breaks. Invalid processors and rasters larger than two million pixels are rejected. No wrapping or rotation is performed.
@ex Forge.DrawTextEffect("NAME", 412.5, 100, "Example", "Stamped", true, true);
!]]
--[[
TODO: Compose named TextEffects AFTER the complete Style render (deferred).

Intent:
- Keep TextEffects and Forge.DrawTextEffect available for user-defined effects.
- sStyle is already required as the first argument; retain this signature and
  validate the Style as other text drawing functions do. Do not add a second API
  merely to pass a Style that the existing call already receives.
- Currently only the Style font and letter spacing feed TextEffects.Render;
  the processor shades a native glyph mask into its own material. The complete
  Style appearance is not rendered first. This is the integration to change.
- Render through the existing Style backend first, then apply the named effect
  to that styled result. Preserve font, size, spacing, color (including live CFG
  color sources), gradient fill, background, glow, shadow, outline, extrusion,
  alpha, and future built-in Style effects such as wear/scuffs/scratches.
- An overlay effect should retain the underlying styled appearance except where
  its explicitly defined operation changes it. Do not silently replace the
  styled fill with the processor's material or discard existing Style layers.
- Keep expanding built-in Style effects independently. Users should not need
  named TextEffects or ENV/Description changes to use built-in Style effects.

Alternative architecture to evaluate before committing to this method:
- Consider a registration API for custom Style effects, exposed in the Style
  Editor alongside built-in effects, instead of requiring a separate text-effect
  drawing method. Users could build an effect like the built-in Style effects
  being developed here, register it, then configure/use it through normal Styles.
- Game-provided effect definitions could live in a game folder and be discovered
  or registered when that game loads. This is a possibility, not a decided path,
  format, naming convention or automatic code-loading policy.
- Decide the registration/discovery API, effect schema, editor control metadata,
  defaults/ranges, validation, inheritance/INI serialization, composition order,
  masks/styled-raster inputs, versioning, caching/invalidation, reload/unregister
  and game-switch cleanup, errors and resource ownership together later.
- Evaluate coexistence/migration with existing TextEffects processors and
  Forge.DrawTextEffect; retain existing callers and user effects until an explicit
  compatibility decision is approved. This note does not authorize removal or
  choose registration over the existing method yet.
- Keep the composition requirements below as inputs to that design discussion.
  Resolve the details with the user before implementation.

Implementation work to resolve before coding:
- Read Forge.DrawTextEffect, TextEffects.Get/Render, FontStyle.Draw/Prep and the
  drawing-context adapters. Reuse their existing rendering and caching paths.
- Define the processor input/composition contract: provide the styled RGBA
  raster as well as the original glyph Alpha/Distance mask and coordinates.
  Specify whether an effect modifies the glyph face, adds outside geometry, or
  intentionally replaces a material; distinguish glyph coverage from alpha
  belonging to Style shadows/glow/background. Preserve antialiasing and alpha.
- Retain the useful native-mask and cached processor implementation. Do not
  create a parallel font renderer or duplicate Style rendering/effect logic.
- Existing Shade(mask,x,y) processors return full RGBA materials, not overlays.
  Design an explicit compatibility/version or mode contract before migration.
  Preserve built-ins (including Stamped/StampedSilver), game-defined processors
  such as FactoryMachined/DepositMachined, user overrides, case-sensitive names,
  deterministic output, reload/error behavior, and current callers. Do not
  silently reinterpret old processors as overlays or remove their API.
- Include the resolved Style appearance and all render-affecting values in
  cache identity/invalidation, including inherited settings, dynamic CFG colors,
  gradients, future wear settings/seeds, and effect/source-file signatures.
  Keep cache limits and resource cleanup; avoid stale output after Style edits.
- Measure the combined Style/effect extents and padding accurately. Preserve
  baseline/placement, centering, font size and spacing, return bounds, and PNG
  export parity. Prevent clipping or applying a Style layer twice. Account for
  parent transforms/scaling; retain current single-line/no-wrap/no-rotation
  contract unless separately authorized to expand it.
- Preserve validation and raster-size limits, bound temporary allocations and
  processing cost, and restore drawing state/resources on success or failure.
- Review affected callers and documentation; obtain file-specific permission
  before changing TextEffects.lua, game Effects.lua, other consumers or APIs.

Verification when authorized:
- Isolated regression checks for legacy processors and explicit overlay mode;
  styled fill/gradient preservation, alpha/mask handling, Style effect layering,
  bounds/centering/overhangs, inherited/live color changes, cache invalidation,
  effect reload/failure, deterministic wear, and resource/size limits.
- Compare preview/export output and performance against existing name effects.
  User handles app/visual verification unless they explicitly authorize otherwise.
- This TODO changes no rendering behavior and does not authorize implementation.
]]
function Forge.DrawTextEffect(sStyle, nX, nY, sText, sEffect, bCenterX, bCenterY)
    assert(_D, "Forge drawing is only available during a render pass.");
    assert(rawtype(sText) == "string" and #sText <= 4096 and utf8.len(sText) and not sText:find("[%z\r\n]"), "Text effects require valid single-line UTF-8 text of at most 4096 bytes.");
    assert(rawtype(sEffect) == "string" and sEffect ~= "", "A named text effect is required.");
    assert(rawtype(nX) == "number" and math.abs(nX) < math.huge and rawtype(nY) == "number" and math.abs(nY) < math.huge, "Text effect coordinates must be finite.");
    if (sText == "" or not sText:find("%S")) then return nX, nY, 0, 0; end
    local oStyle = assert(GetFontStyle(sStyle), "Text effects require an existing Style.");
    if (_bAutoUpdateStyle) then oStyle.Update(); end
    local pEffects = FS.Game.Effects;
    if (pEffects == "") then pEffects = nil; end
    local sStamp = pEffects and imageStamp(pEffects) or "missing";
    local tEffect = TextEffects.Get(sEffect, pEffects, sStamp, UserEnv.Get());
    local tMeasure = {SetDrawingFont = function() end, SetFilteringMode = function() end, GetTextWidth = function() return 0; end, GetTextHeight = function() return 0; end};
    local nSpacing = oStyle.Prep(tMeasure, "AA") - oStyle.Prep(tMeasure, "");
    local oBitmap, nWidth, nHeight = TextEffects.Render(oStyle.GetFont(), nSpacing, sText, sEffect, tEffect);
    local nLeft = bCenterX == true and nX - nWidth / 2 or nX;
    local nTop = bCenterY == true and nY - nHeight / 2 or nY;
    if (oBitmap) then _D.DrawImage(oBitmap, nLeft, nTop, nWidth, nHeight, true); end
    return nLeft, nTop, nWidth, nHeight;
end

--[[!
@fqxn CFS.Modules.Forge.Functions.DrawTextCurved
@pulsarlua function Forge.DrawTextCurved
@desc Draws one plain UTF-8 text line centered on a circular arc using an existing Style at its configured size. X/Y identify the midpoint of the text line, not the circle's center. With bBelow false or omitted, the middle arches upward and the ends sit lower; true reverses the arc while keeping letters upright. Measures prefix advances through Style.Prep so configured letter spacing and native pair spacing contribute to placement. Each code point is rotated tangent to the arc and drawn through the normal Style.Draw path, retaining its effects; this does not perform joined-script or combining-character shaping across glyphs. No text is shrunk, wrapped or stretched. Existing text calls are unchanged.
@param string sStyle Existing Style name.
@param number nX Horizontal midpoint of the text arc in card-space coordinates.
@param number nY Vertical position of the middle of the text line in card-space coordinates.
@param string sText Plain, valid UTF-8 single-line text; an empty string draws nothing.
@param number nRadius Positive finite arc radius in card-space coordinates; larger radii produce flatter text.
@param boolean bBelow Optional lower-arc direction; defaults to false.
@ret number nWidth Measured straight-line advance in pixels, not the curved bounding-box width.
@ret number nHeight Native font line height, not the curved bounding-box height.
@error Requires an active render pass, an existing Style, single-line UTF-8 text and a positive finite radius. Text must occupy at most a semicircle; change the radius or Style if it is too long.
@ex
Forge.DrawTextCurved("NAME", 412.5, 175, "Eternal Warden", 650);
Forge.DrawTextCurved("NAME", 412.5, 730, "Arden Raxor", 650, true);
!]]
function Forge.DrawTextCurved(sStyle, nX, nY, sText, nRadius, bBelow)
    assert(_D, "Forge drawing is only available during a render pass.");
    assert(rawtype(sText) == "string" and not sText:find("[\r\n]"), "Curved text requires a single text line.");
    assert(rawtype(nRadius) == "number" and nRadius > 0 and nRadius < math.huge, "Text arc radius must be a positive finite number.");
    assert(bBelow == nil or rawtype(bBelow) == "boolean", "Lower text arc flag must be boolean.");
    local oStyle = assert(GetFontStyle(sStyle), "Curved text requires an existing Style.");

    if (_bAutoUpdateStyle) then oStyle.Update(); end

    -- 1. Remove fixed effect padding from advances, without changing the Style.
    local nEffectWidth  = oStyle.Prep(_D, "");
    local nWidth        = oStyle.Prep(_D, sText) - nEffectWidth;
    local nHeight       = _D.GetTextHeight(sText);
    local nDirection    = bBelow and -1 or 1;
    local sPrefix       = "";
    local tGlyphs       = {};
    assert(nWidth <= math.pi * nRadius, "Curved text exceeds a semicircle; increase the radius or adjust its Style.");

    -- 2. Validate and measure the whole line before drawing any of its glyphs.
    for _, nCodePoint in utf8.codes(sText) do
        local sGlyph    = utf8.char(nCodePoint);
        local nGlyphW   = _D.GetTextWidth(sGlyph);
        sPrefix = sPrefix..sGlyph;
        local nAdvance  = oStyle.Prep(_D, sPrefix) - nEffectWidth;
        tGlyphs[#tGlyphs + 1] = {Text = sGlyph, Width = nGlyphW, Offset = nAdvance - nGlyphW / 2 - nWidth / 2};
    end

    -- 3. Keep each glyph upright and tangent to the requested upper or lower arc.
    for _, tGlyph in ipairs(tGlyphs) do
        local nTheta    = tGlyph.Offset / nRadius;
        local nPointX   = nX + nRadius * math.sin(nTheta);
        local nPointY   = nY + nDirection * nRadius * (1 - math.cos(nTheta));
        local nAngle    = floor((-nDirection * math.deg(nTheta)) % 360);
        local nRadians  = math.rad(nAngle);
        local nDrawX    = nPointX - math.cos(nRadians) * tGlyph.Width / 2 - math.sin(nRadians) * nHeight / 2;
        local nDrawY    = nPointY + math.sin(nRadians) * tGlyph.Width / 2 - math.cos(nRadians) * nHeight / 2;
        oStyle.Draw(_Object, _D, _InternalDC, floor(nDrawX), floor(nDrawY), tGlyph.Text, nAngle);
    end

    return nWidth, nHeight;
end


--[[!
@fqxn CFS.Modules.Forge.Private.Functions.drawStyledText
@desc Shared styled-run parsing, measurement and drawing for both styled-text calls.
@vis private
!]]
local function drawStyledText(sStyle, nRawX, nRawY, sText, vCenterX, vCenterY, vAngle, vWrap, tArguments, nWidth, tModes)
    local fWrap         = rawtype(vWrap)        == "function"   and vWrap       or false;
    local bCenterX      = rawtype(vCenterX)     == "boolean"    and vCenterX    or false;
    local bCenterY      = rawtype(vCenterY)     == "boolean"    and vCenterY    or false;

    --------------------------------------------------------------------
    -- PARSE HELPERS
    --------------------------------------------------------------------
    --[[!
    @fqxn CFS.Modules.Forge.Private.Functions.BuildRuns2
    @desc Splits styled text into drawing runs and accumulated plain text.
    @param any sIn Value supplied as sIn.
    @vis private
    !]]
    local function BuildRuns(sIn)
        local sTags = sIn:upper();
        local tRuns  = {};
        local sPlain = "";

        local i = 1;
        local n = #sIn;

        while (i <= n) do
            local a = sIn:find("<", i, true);

            if not a then
                local s = sIn:sub(i);
                if (#s > 0) then
                    tRuns[#tRuns + 1] = { Style = sStyle, Text = s };
                    sPlain = sPlain .. s;
                end
                break;
            end

            if (a > i) then
                local s = sIn:sub(i, a - 1);
                tRuns[#tRuns + 1] = { Style = sStyle, Text = s };
                sPlain = sPlain .. s;
            end

            local b = sIn:find(">", a + 1, true);
            if not b then
                local s = sIn:sub(a);
                tRuns[#tRuns + 1] = { Style = sStyle, Text = s };
                sPlain = sPlain .. s;
                break;
            end

            local tag = sIn:sub(a + 1, b - 1):upper();
            local close = "</" .. tag .. ">";
            local c = sTags:find(close, b + 1, true);

            if not c then
                local s = sIn:sub(a);
                tRuns[#tRuns + 1] = { Style = sStyle, Text = s };
                sPlain = sPlain .. s;
                break;
            end

            local inner = sIn:sub(b + 1, c - 1);
            local use = GetFontStyle(tag) and tag or sStyle;

            tRuns[#tRuns + 1] = { Style = use, Text = inner };
            sPlain = sPlain .. inner;

            i = c + #close;
        end

        return tRuns, sPlain;
    end

    --------------------------------------------------------------------
    -- PARSE (runs + plain string)
    --------------------------------------------------------------------
    local tRunsSrc, sPlain = BuildRuns(sText);

    --------------------------------------------------------------------
    -- UPDATE STYLES (if requested)
    --------------------------------------------------------------------
    if (_bAutoUpdateStyle) then
        local oDef = GetFontStyle(sStyle);
        if (oDef and oDef.Update) then
            oDef.Update();
        end

        for _, r in ipairs(tRunsSrc) do
            local o = GetFontStyle(r.Style);
            if (o and o.Update) then
                o.Update();
            end
        end
    end

    local nPadX = 1; -- preserve the existing spacing between style runs

    -- Both public calls measure the same styled runs, including effect bounds.
    local function MeasureLine(tSegs)
        local nX = 0;

        local nLineMinX = 0;
        local nLineMaxX = 0;
        local nLineMinY = 0;
        local nLineMaxY = 0;

        for _, seg in ipairs(tSegs) do
            local oStyle = GetFontStyle(seg.Style) or GetFontStyle(sStyle);
            local sPart  = seg.Text;

            -- ensure correct font set
            oStyle.Prep(_D, sPart, false);

            -- true ink bounds (includes your shadow/outline/etc via Prep)
            local nTotalW, nTotalH, nMinX, nMinY = oStyle.Prep(_D, sPart, true);

            -- LAYOUT RULE:
            -- place ink-box start at nX (so negative nMinX can't backtrack into previous segment)
            local nPartMinX = nX;
            local nPartMaxX = nX + nTotalW;

            local nPartMinY = nMinY;
            local nPartMaxY = nMinY + nTotalH;

            if (nLineMinX > nPartMinX) then nLineMinX = nPartMinX end
            if (nLineMaxX < nPartMaxX) then nLineMaxX = nPartMaxX end
            if (nLineMinY > nPartMinY) then nLineMinY = nPartMinY end
            if (nLineMaxY < nPartMaxY) then nLineMaxY = nPartMaxY end

            nX = nX + nTotalW + nPadX;
        end

        local nLineW = nLineMaxX - nLineMinX;
        local nLineH = nLineMaxY - nLineMinY;
        return {MinX = nLineMinX, MinY = nLineMinY, W = nLineW, H = nLineH};
    end

    -- Byte ranges come from UTF-8 character boundaries and retain style ownership.
    local function SliceRuns(nFirst, nLast)
        local tSegs = {};
        local nOffset = 1;
        for _, tRun in ipairs(tRunsSrc) do
            local nEnd = nOffset + #tRun.Text - 1;
            local nStart = math.max(nFirst, nOffset);
            local nStop = math.min(nLast, nEnd);
            if (nStart <= nStop) then
                tSegs[#tSegs + 1] = {Style = tRun.Style, Text = tRun.Text:sub(nStart - nOffset + 1, nStop - nOffset + 1)};
            end
            nOffset = nEnd + 1;
            if (nOffset > nLast) then break; end
        end
        return tSegs;
    end

    --------------------------------------------------------------------
    -- WRAP (wrapper contract is plain string)
    --------------------------------------------------------------------
    local tLines        = {};
    local nStartOffsetX = 0;
    local nStartOffsetY = 0;

    if (fWrap) then
        local oDef = GetFontStyle(sStyle);
        local nW, nH = oDef.Prep(_D, sPlain);
        tLines, nStartOffsetX, nStartOffsetY = fWrap(nW, nH, sPlain, vAngle, tArguments);
    elseif (not nWidth) then
        tLines[1] = sPlain;
    end

    --------------------------------------------------------------------
    -- BUILD PER-LINE SEGMENTS (preserves style runs across wrapped lines)
    --------------------------------------------------------------------
    local tLineSegs = {};
    local tLineScales = {};
    local tEmptyHeights = {};
    if (nWidth) then
        local tEntries = {};
        local nFirst = 1;
        repeat
            local nBreak = sPlain:find("\n", nFirst, true);
            tEntries[#tEntries + 1] = {First = nFirst, Last = nBreak and nBreak - 1 or #sPlain};
            if (not nBreak) then break; end
            nFirst = nBreak + 1;
        until false;
        assert(#tModes == #tEntries, "DrawStyledTextFit requires one mode per newline-separated entry.");
        for nEntry in ipairs(tEntries) do
            assert(tModes[nEntry] == "Wrap" or tModes[nEntry] == "Shrink", "DrawStyledTextFit modes must be Wrap or Shrink.");
        end

        local function AddLine(nStart, nEnd, bShrink)
            local tSegs = SliceRuns(nStart, nEnd);
            local tInfo = MeasureLine(tSegs);
            local nLine = #tLineSegs + 1;
            tLineSegs[nLine] = tSegs;
            tLineScales[nLine] = bShrink and tInfo.W > nWidth and nWidth / tInfo.W or 1;
            if (#tSegs == 0) then
                local _, nHeight = GetFontStyle(sStyle).Prep(_D, " ");
                tEmptyHeights[nLine] = nHeight;
            end
        end

        for nEntry, tEntry in ipairs(tEntries) do
            if (tModes[nEntry] == "Shrink" or tEntry.First > tEntry.Last) then
                AddLine(tEntry.First, tEntry.Last, tModes[nEntry] == "Shrink");
            else
                local tCharacters = {};
                for nByte, nCodePoint in utf8.codes(sPlain:sub(tEntry.First, tEntry.Last)) do
                    local nStart = tEntry.First + nByte - 1;
                    tCharacters[#tCharacters + 1] = {First = nStart, Last = nStart + #utf8.char(nCodePoint) - 1,
                        Space = nCodePoint == 32 or nCodePoint == 9};
                end
                local nStart = 1;
                while (nStart <= #tCharacters) do
                    local nFit = nStart - 1;
                    local nSpace;
                    for nCharacter = nStart, #tCharacters do
                        local tInfo = MeasureLine(SliceRuns(tCharacters[nStart].First, tCharacters[nCharacter].Last));
                        if (tInfo.W > nWidth) then break; end
                        nFit = nCharacter;
                        if (tCharacters[nCharacter].Space and nCharacter > nStart) then nSpace = nCharacter; end
                    end
                    -- A character wider than the limit remains at its original size in Wrap mode.
                    if (nFit < nStart) then nFit = nStart; end
                    local nEnd = nFit;
                    if (nFit < #tCharacters and nSpace) then
                        nEnd = nSpace - 1;
                        while (nEnd > nStart and tCharacters[nEnd].Space) do nEnd = nEnd - 1; end
                    end
                    AddLine(tCharacters[nStart].First, tCharacters[nEnd].Last, false);
                    nStart = nEnd + 1;
                    if (nStart <= #tCharacters) then
                        while (nStart <= #tCharacters and tCharacters[nStart].Space) do nStart = nStart + 1; end
                    end
                end
            end
        end
    else
        do
            local nRun = 1;
            local nPos = 1;

            for iLine, sLine in ipairs(tLines) do
                local tSegs = {};
                local nRemain = #sLine;

                while (nRemain > 0) do
                    local r = tRunsSrc[nRun];
                    if not r then
                        tSegs[#tSegs + 1] = { Style = sStyle, Text = sLine:sub(#sLine - nRemain + 1) };
                        break;
                    end

                    local sRunText = r.Text;
                    local nRunRemain = (#sRunText - nPos) + 1;

                    if (nRunRemain <= 0) then
                        nRun = nRun + 1;
                        nPos = 1;
                    else
                        local nTake = math.min(nRunRemain, nRemain);
                        local sPart = sRunText:sub(nPos, nPos + nTake - 1);

                        tSegs[#tSegs + 1] = { Style = r.Style, Text = sPart };

                        nPos = nPos + nTake;
                        nRemain = nRemain - nTake;

                        if (nPos > #sRunText) then
                            nRun = nRun + 1;
                            nPos = 1;
                        end
                    end
                end

                tLineSegs[iLine] = tSegs;
            end
        end
    end

    --------------------------------------------------------------------
    -- MEASURE BLOCK (INK-BOX LAYOUT: neutralize negative bearings)
    --------------------------------------------------------------------
    local tLineInfo = {};
    local nBlockW = 0;
    local nBlockH = 0;
    for iLine, tSegs in ipairs(tLineSegs) do
        local tInfo = MeasureLine(tSegs);
        tInfo.H = tEmptyHeights[iLine] or tInfo.H;
        tLineInfo[iLine] = tInfo;
        local nScale = tLineScales[iLine] or 1;
        nBlockW = math.max(nBlockW, tInfo.W * nScale);
        nBlockH = nBlockH + tInfo.H * nScale;
    end

    --------------------------------------------------------------------
    -- BASE POSITION (top-left of the block)
    --------------------------------------------------------------------
    local nBaseX = bCenterX and (nRawX - (nBlockW / 2)) or nRawX;
    local nBaseY = bCenterY and (nRawY - (nBlockH / 2)) or nRawY;

    nBaseX = nBaseX + (nStartOffsetX or 0);
    nBaseY = nBaseY + (nStartOffsetY or 0);

    --------------------------------------------------------------------
    -- DRAW PASS (INK-BOX LAYOUT: drawX = penX - nMinX)
    --------------------------------------------------------------------
    local nY = nBaseY;

    local function DrawLine(tSegs, nX, nLineY)
        for _, seg in ipairs(tSegs) do
            local oStyle = GetFontStyle(seg.Style) or GetFontStyle(sStyle);
            local sPart  = seg.Text;

            oStyle.Prep(_D, sPart, false);

            local nTotalW, nTotalH, nMinX, nMinY = oStyle.Prep(_D, sPart, true);

            -- KEY FIX:
            -- draw so that the ink-box starts at nX (neutralizes negative bearings / kerning tuck)
            local nDrawX = nX - (nMinX or 0);
            local nDrawY = nLineY;

            --TEST (keep it, but make it match the real ink-box)
            --local R = math.random;
            --D.DrawRectangle(floor(nX), floor(nY), floor(nTotalW), floor(nTotalH), ColorRGBA(R(1, 255),R(1, 255),R(1, 255),60));
            --TEST

            oStyle.Draw(_Object, _D, _InternalDC, floor(nDrawX), floor(nDrawY), sPart, vAngle);

            nX = nX + nTotalW + nPadX;
        end
    end

    for iLine, tSegs in ipairs(tLineSegs) do
        local tInfo = tLineInfo[iLine];
        local nScale = tLineScales[iLine] or 1;
        if (nScale < 1) then
            _D.WithScale(nBaseX, nY, nScale, function()
                DrawLine(tSegs, 0, -(tInfo.MinY or 0));
            end);
        else
            DrawLine(tSegs, nBaseX, nY - (tInfo.MinY or 0));
        end
        nY = nY + tInfo.H * nScale;
    end

    return nBaseX, nBaseY, nBlockW, nBlockH;
end
--[[!
@fqxn CFS.Modules.Forge.Functions.DrawStyledText
@pulsarlua function Forge.DrawStyledText
@desc Draws text containing inline style markup onto the active card render target.

<p>
  Renders text that includes inline style tags (e.g. <code>&lt;BOLD&gt;</code>,
  <code>&lt;ITALIC&gt;</code>) using multiple FontStyles in a single draw call.
  This function is intended for CardSet <code>Draw</code> scripts that require
  rich text composition.
</p>

<h3>Behavior</h3>
<ul>
  <li>Parses inline style tags and resolves them against <code>STYLE</code>.</li>
  <li>Preserves style runs across wrapped lines.</li>
  <li>Uses ink-box layout to neutralize negative bearings and kerning artifacts.</li>
  <li>Supports centering, rotation, and custom wrapping behavior.</li>
</ul>

<h3>Notes</h3>
<ul>
  <li>Must be called from within an active card draw pass.</li>
  <li>Tags that do not resolve to a known style fall back to the base style.</li>
  <li>Returns the top-left position and total size of the rendered text block.</li>
</ul>


@param string  sStyle   Base FontStyle name.
@param number  nRawX    Base X position in card-space coordinates.
@param number  nRawY    Base Y position in card-space coordinates.
@param string  sText    Text with inline style markup.
@param boolean|nil vCenterX Optional horizontal centering flag.
@param boolean|nil vCenterY Optional vertical centering flag.
@param number|nil vAngle   Optional rotation angle (degrees).
@param function|nil vWrap Optional wrapping function.
@param any ... Extra arguments passed as a table to the optional wrapping callback.
@ret number nX       Top-left X position of the rendered block.
@ret number nY       Top-left Y position of the rendered block.
@ret number nWidth   Total width of the rendered block.
@ret number nHeight  Total height of the rendered block.

@ex
-- Draw a description line with inline emphasis
-- Note: there must exist a Style named "BOLD"
Forge.DrawStyledText(
    "BODY",
    60, 820,
    "Deal <BOLD>3 damage</BOLD> to all enemy units.",
    false, false
);
        !]]
Forge.DrawStyledText = function(sStyle, nRawX, nRawY, sText, vCenterX, vCenterY, vAngle, vWrap, ...)
    return drawStyledText(sStyle, nRawX, nRawY, sText, vCenterX, vCenterY, vAngle, vWrap, {...});
end

--[[!
@fqxn CFS.Modules.Forge.Functions.DrawStyledTextFit
@pulsarlua function Forge.DrawStyledTextFit
@desc Draws styled text to a pixel width, with one Wrap or Shrink mode per newline-separated entry.
    Wrap retains font sizes and breaks long words at UTF-8 character boundaries. A single character
    wider than the limit remains at its original size. Shrink uniformly scales an entry and its
    effects onto one line when needed; it never enlarges text or changes saved styles. Wrapped
    continuations inherit their entry's mode. Entries stack vertically without a height limit.
    Blank entries reserve a base-style line. Existing inline-style parsing is shared with DrawStyledText.
@param string sStyle Base FontStyle name.
@param number nX Left position in card pixels.
@param number nY Top position in card pixels.
@param string sText Styled text with newline-separated entries.
@param number nWidth Positive finite maximum line width in pixels.
@param table tModes One "Wrap" or "Shrink" string for each entry, including blank entries.
@ret number nX Left position of the rendered block.
@ret number nY Top position of the rendered block.
@ret number nWidth Measured block width.
@ret number nHeight Measured block height, including wrapped lines.

@ex -- Requires an existing style named BODY.
local sAbilities =
    "Deal 3 damage to each enemy within range.\n" ..
    "Draw two cards, then discard one card.\n" ..
    "Gain 1 armor until your next turn.";

Forge.DrawStyledTextFit(
    "BODY",
    60, 100,
    sAbilities,
    240,
    {
        "Wrap",   -- First ability wraps at its original size.
        "Shrink", -- Second stays on one line, shrinking if needed.
        "Wrap",   -- Third wraps at its original size.
    }
);
!]]
Forge.DrawStyledTextFit = function(sStyle, nX, nY, sText, nWidth, tModes)
    assert(rawtype(sText) == "string", "DrawStyledTextFit requires a text string.");
    assert(rawtype(nWidth) == "number" and nWidth > 0 and nWidth < math.huge, "DrawStyledTextFit requires a positive finite pixel width.");
    assert(rawtype(tModes) == "table", "DrawStyledTextFit requires a table of entry modes.");
    assert(GetFontStyle(sStyle), "DrawStyledTextFit requires an existing base style.");
    sText = sText:gsub("\r\n", "\n"):gsub("\r", "\n");
    return drawStyledText(sStyle, nX, nY, sText, false, false, nil, nil, {}, nWidth, tModes);
end

return Forge;
