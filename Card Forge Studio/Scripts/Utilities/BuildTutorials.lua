local wx = require("wx");
local Markdown = require("Manual.Markdown");
local BuildTutorials = {};

--[[!
@fqxn CFS.Modules.BuildTutorials
@desc Builds the standalone tutorial website from Sort.md section mappings, numbered lesson directories and Markdown steps. The browser reads prebuilt HTML and local assets only.
!]]

--[[!
@fqxn CFS.Modules.BuildTutorials.Functions.build
@desc Validates all tutorial inputs and writes index.html only after rendering succeeds. Does not load games, launch a browser or alter Markdown.
@param string pWebsite Tutorial website directory.
@param string pSource Tutorial source directory.
@return string pIndex Generated entry page.
@return number nTopics Topic count.
@return number nSteps Step count.
!]]
function BuildTutorials.build(pWebsite, pSource)
    assert(type(pWebsite) == "string" and pWebsite ~= "", "A tutorial website directory is required.");
    assert(type(pSource) == "string" and pSource ~= "", "A tutorial source directory is required.");

    local function readFile(pFile)
        local hFile = assert(io.open(pFile, "rb"));
        local sText = hFile:read("a");
        local bClosed, sError = hFile:close();
        assert(sText, "Cannot read tutorial file: "..pFile);
        assert(bClosed, sError);
        return sText;
    end


    -- The source stays inside the portable website; only relative URLs reach HTML.
    pWebsite = pWebsite:gsub("\\", "/"):gsub("/+$", "");
    pSource = pSource:gsub("\\", "/"):gsub("/+$", "");
    assert(pSource:sub(1, #pWebsite + 1) == pWebsite.."/", "Tutorial sources must be inside the website.");
    local sSourceURL = pSource:sub(#pWebsite + 2);
    assert(not ("/"..sSourceURL.."/"):find("/../", 1, true), "Invalid tutorial source path.");

    local function listNames(pFolder, nFlags)
        local oFolder = wx.wxDir(pFolder);
        assert(oFolder:IsOpened(), "Cannot open tutorial directory: "..pFolder);
        local tNames = {};
        local bFound, sName = oFolder:GetFirst("", nFlags);
        while (bFound) do
            tNames[#tNames + 1] = sName;
            bFound, sName = oFolder:GetNext();
        end
        oFolder:delete();
        return tNames;
    end

    local function readHeading(pFile)
        local sText = readFile(pFile):gsub("\r\n", "\n");
        local sTitle, sBody = sText:match("^# ([^\n]+)\n(.*)$");
        assert(sTitle and sTitle:match("%S"), "Expected a first-line Markdown heading: "..pFile);
        return sTitle, sBody;
    end

    local tSections, tSectionMap = {}, {};
    for sLine in (readFile(pSource.."/Sort.md").."\n"):gmatch("([^\n]*)\n") do
        sLine = sLine:gsub("\r$", "");
        if (sLine:match("%S") and not sLine:match("^# ")) then
            local sLetter, sTitle = sLine:match("^([A-Z])%s*=%s*(%S.-)%s*$");
            assert(sLetter, "Expected LETTER = Section name in Sort.md: "..sLine);
            assert(not tSectionMap[sLetter], "Duplicate section letter: "..sLetter);
            local tSection = {title = sTitle, topics = {}, orders = {}};
            tSections[#tSections + 1] = tSection;
            tSectionMap[sLetter] = tSection;
        end
    end
    assert(#tSections > 0, "Sort.md must define sections.");

    for _, sFolder in ipairs(listNames(pSource, wx.wxDIR_DIRS)) do
        local sLetter, sNumber = sFolder:match("^([A-Z])(%d+)$");
        assert(sLetter, "Expected a lesson directory such as B0000: "..sFolder);
        local tSection = assert(tSectionMap[sLetter], "Unmapped lesson section: "..sFolder);
        local nOrder = assert(tonumber(sNumber));
        assert(not tSection.orders[nOrder], "Duplicate numeric lesson order: "..sFolder);
        tSection.orders[nOrder] = true;
        local pLesson = pSource.."/"..sFolder;
        local sTitle, sMetadata = readHeading(pLesson.."/Lesson.md");
        local sID = sMetadata:match("^%s*ID:%s*([A-Za-z][A-Za-z0-9_%-]*)%s*$");
        assert(sID, "Lesson.md requires ID: StableLessonID after its heading: "..sFolder);
        local tTopic = {id = sID, title = sTitle, category = tSection.title, section = sLetter, order = nOrder, folder = sFolder, steps = {}};
        for _, sFile in ipairs(listNames(pLesson, wx.wxDIR_FILES)) do
            local sStep = sFile:match("^Step(%d+)%.md$");
            if (sStep) then
                local sStepTitle, sBody = readHeading(pLesson.."/"..sFile);
                tTopic.steps[#tTopic.steps + 1] = {id = tonumber(sStep), title = sStepTitle, markdown = sBody};
            end
        end
        table.sort(tTopic.steps, function(tLeft, tRight) return tLeft.id < tRight.id; end);
        tSection.topics[#tSection.topics + 1] = tTopic;
    end
    local tTopics = {};
    for _, tSection in ipairs(tSections) do
        table.sort(tSection.topics, function(tLeft, tRight) return tLeft.order < tRight.order; end);
        for nLesson, tTopic in ipairs(tSection.topics) do
            tTopic.number = nLesson;
            tTopics[#tTopics + 1] = tTopic;
        end
    end

    local function encodeURL(sPath)
        return (sPath:gsub("([^%w%-%._~/])", function(sByte)
            return string.format("%%%02X", sByte:byte());
        end));
    end

    local function renderStep(tTopic, sMarkdown)
        local sBody = Markdown.render(sMarkdown);
        -- Resolve rendered image nodes, so fenced code and inline code remain untouched.
        sBody = sBody:gsub('<img src="([^"]*)" alt="([^"]*)"([^>]*)>', function(sURL, sCaption, sAttributes)
            assert(not sURL:match("^%a[%w+.-]*:") and not sURL:match("^//"), "Tutorial images must be local to their lesson.");
            local sFile = sURL:gsub("^/", ""):gsub("&amp;", "&"):gsub("&quot;", '"'):gsub("&#39;", "'"):gsub("&lt;", "<"):gsub("&gt;", ">");
            sFile = sFile:gsub("%%(%x%x)", function(sHex) return string.char(tonumber(sHex, 16)); end);
            assert(sFile ~= "" and sFile ~= "." and sFile ~= ".." and not sFile:find("[/\\:%z\1-\31]"), "Expected a lesson-local image filename: "..sURL);
            local hImage = io.open(pSource.."/"..tTopic.folder.."/"..sFile, "rb");
            local sImageURL = "Images/Missing.png";
            if (hImage) then
                assert(hImage:close());
                sImageURL = encodeURL(sSourceURL.."/"..tTopic.folder.."/"..sFile);
            end
            return '<figure data-figure-file="'..Markdown.escape(sFile)..'"><img class="img-fluid" src="'..sImageURL..'" alt="'..sCaption..'" loading="lazy"><figcaption>'..sCaption..'</figcaption></figure>';
        end);
        -- A standalone image is a block figure rather than a figure inside a paragraph.
        sBody = sBody:gsub("<p>%s*(<figure.-</figure>)%s*</p>", "%1");
        for sURL in sBody:gmatch('href="([^"]*)"') do
            assert(not sURL:match("^/") and not sURL:match("^[Ff][Ii][Ll][Ee]:") and not sURL:match("^%a:[/\\]"), "Internal tutorial links must be relative: "..sURL);
        end
        return sBody;
    end

    local sTemplate = readFile(pSource.."/Template.html");
    local tNavigation, tContent = {}, {};
    local tSeenTopics = {};
    local sCategory;
    local nSteps = 0;

    assert(type(tTopics) == "table" and #tTopics > 0, "Tutorial order must contain topics.");
    for _, sAsset in ipairs({
        "tutorials.css", "tutorials.js", "Vendor/bootstrap.min.css",
        "Vendor/prism.min.js", "Vendor/prism-lua.min.js",
        "Vendor/prism-okaidia.min.css", "Images/Missing.png",
    }) do
        assert(#readFile(pWebsite.."/"..sAsset) > 0, "Empty tutorial asset: "..sAsset);
    end

    for nTopic, tTopic in ipairs(tTopics) do
        assert(type(tTopic.id) == "string" and tTopic.id:match("^[A-Za-z][A-Za-z0-9_%-]*$"), "Invalid tutorial topic ID.");
        assert(not tSeenTopics[tTopic.id], "Duplicate tutorial topic ID: "..tTopic.id);
        tSeenTopics[tTopic.id] = true;
        assert(type(tTopic.title) == "string" and tTopic.title ~= "", "A tutorial topic needs a title.");

        assert(type(tTopic.steps) == "table" and #tTopic.steps > 0, "A tutorial topic needs steps.");
        if (sCategory ~= tTopic.section) then
            sCategory = tTopic.section;
            tNavigation[#tNavigation + 1] = '<h2 class="nav-category">'..Markdown.escape(tTopic.category)..'</h2>';
        end

        local tStepLinks, tSteps = {}, {};
        local tSeenSteps = {};
        for nStep, tStep in ipairs(tTopic.steps) do
            assert(type(tStep.id) == "number" and tStep.id > 0 and tStep.id % 1 == 0, "Invalid tutorial step ID.");
            assert(not tSeenSteps[tStep.id], "Duplicate tutorial step ID.");
            tSeenSteps[tStep.id] = true;
            assert(type(tStep.title) == "string" and tStep.title ~= "", "A tutorial step needs a title.");

            local sID = tTopic.id.."-Step"..tStep.id;
            local sBody = renderStep(tTopic, tStep.markdown);

            tStepLinks[#tStepLinks + 1] = '<a class="btn step-link" href="#'..sID..'">'..nStep..'. '..Markdown.escape(tStep.title)..'</a>';
            tSteps[#tSteps + 1] = '<article class="tutorial-step" id="'..sID..'" data-step="'..tStep.id..'" data-title="'..Markdown.escape(tStep.title)..'" tabindex="-1"><h2>'..Markdown.escape(tStep.title)..'</h2><div class="lesson-copy">'..sBody..'</div></article>';
            nSteps = nSteps + 1;
        end

        local sFirstID = tTopic.id.."-Step"..tTopic.steps[1].id;
        tNavigation[#tNavigation + 1] = '<a href="#'..sFirstID..'" data-topic-link="'..tTopic.id..'"><span>'..tTopic.number..'</span>'..Markdown.escape(tTopic.title)..'</a>';
        tContent[#tContent + 1] = '<section class="tutorial-topic" data-topic="'..tTopic.id..'" data-title="'..Markdown.escape(tTopic.title)..'" data-category="'..Markdown.escape(tTopic.category)..'"><header class="hero"><p class="eyebrow">'..Markdown.escape(tTopic.category)..' / '..tTopic.number..'</p><h1>'..Markdown.escape(tTopic.title)..'</h1></header><nav class="step-navigation d-flex flex-wrap gap-2" aria-label="Steps in '..Markdown.escape(tTopic.title)..'">'..table.concat(tStepLinks)..'</nav>'..table.concat(tSteps)..'</section>';
    end

    for sToken, sValue in pairs({NAVIGATION = table.concat(tNavigation, "\n"), CONTENT = table.concat(tContent, "\n")}) do
        local sMarker = "{{"..sToken.."}}";
        local nFirst, nLast = sTemplate:find(sMarker, 1, true);
        assert(nFirst and not sTemplate:find(sMarker, nLast + 1, true), "Expected one template marker: "..sMarker);
        sTemplate = sTemplate:sub(1, nFirst - 1)..sValue..sTemplate:sub(nLast + 1);
    end

    local pIndex = pWebsite.."/index.html";
    local hIndex = assert(io.open(pIndex, "wb"));
    local bWritten, sWriteError = hIndex:write(sTemplate);
    local bClosed, sCloseError = hIndex:close();
    assert(bWritten, sWriteError);
    assert(bClosed, sCloseError);
    return pIndex, #tTopics, nSteps;
end

return BuildTutorials;
