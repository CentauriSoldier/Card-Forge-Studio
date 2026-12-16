--[[!
@fqxn CFS.Windows.Architect.DieMesh
@desc Builds convex dice from face normals. Each numbered face is clipped against the other supporting planes and cached in local space.
!]]
local DieMesh = {};
local _tCache = {};
local _nTau = 2 * math.pi;

--[[!
@fqxn CFS.Windows.Architect.DieMesh.normals
@desc Generates regular solids, trapezohedra and a spherical hundred-face die with antipodal pairs.
!]]
local function normals(nSides)
    local t = {};
    --[[!
    @fqxn CFS.Windows.Architect.DieMesh.add
    @desc Normalizes a face direction and pairs opposite numbers where the solid permits it.
    !]]
    local function add(x, y, z)
        local n = math.sqrt(x*x + y*y + z*z);
        t[#t + 1] = {x/n, y/n, z/n};
    end
    if (nSides == 4) then
        add(1,1,1); add(1,-1,-1); add(-1,-1,1); add(-1,1,-1);
        return t;
    elseif (nSides == 6) then
        add(0,0,1); add(0,1,0); add(1,0,0);
    elseif (nSides == 24) then
        -- Tetrakis hexahedron. The face numbered 24 borders 16, 21 and 5.
        for _, v in ipairs({
            {-1,0,-2},{1,0,-2},{-1,2,0},{0,-1,-2},{0,-1,2},{0,2,1},
            {2,-1,0},{2,1,0},{-2,0,-1},{0,2,-1},{1,2,0},{2,0,-1}
        }) do add(v[1],-v[2],v[3]); end

    elseif (nSides == 8 or nSides == 10 or nSides == 12 or nSides == 16 or nSides == 20) then
        -- Upper rings follow the physical configurations catalogued at aleakybos.ch/Configurations.htm.
        -- Adjacent icosahedral normals have dot product sqrt(5)/3.
        local nArc = math.deg(math.acos(math.sqrt(10)/4));
        local tRings = {
            [8] = {{1/math.sqrt(3), 45, 8,6,4,2}},
            [10] = {{0.50, 0, 10,6,4,8,2}},
            [12] = {{1,0,12}, {1/math.sqrt(5),126,11,10,8,7,9}},
            [16] = {{0.66, 0, 16,2,14,4,12,6,10,8}},
            [20] = {{1,0,20}, {math.sqrt(5)/3,150,8,14,2}, {1/3,150-nArc,10,6,18}, {1/3,150+nArc,16,4,12}},
        };
        for _, ring in ipairs(tRings[nSides]) do
            local z = ring[1];
            local r = math.sqrt(1-z*z);
            for j = 3, #ring do
                local a = math.rad(ring[2]) + _nTau*(j-3)/(#ring-2);
                local x, y = r*math.cos(a), -r*math.sin(a);
                t[ring[j]] = {x,y,z};
                t[nSides+1-ring[j]] = {-x,-y,-z};
            end
        end
        return t;
    elseif (nSides == 100) then
        -- Antipodal unit normals from electrostatic relaxation followed by
        -- a least-norm Newton solve for equal planar areas on the unit insphere.
        -- Twelve pentagons and eighty-eight hexagons. Opposites sum to 101.
        -- Clockwise around 100 as pictured on Dice Game Depot's Ancient Copper D100.
        -- The unseen hemisphere uses complementary values, not a verified replica.
        for _, v in ipairs({
            {0, 0, -1},
            {0.31478795335545795, 0.15533478109816218, 0.9363651265417077},
            {0.4353453610769249, 0.17257799184289577, -0.8835673450961592},
            {0.2388529968354749, -0.2977759945597241, 0.9242719853845404},
            {-0.2756288219155836, 0.1603921472961486, 0.9477885373938421},
            {0.12163555632605802, 0.36028305983991477, -0.9248788613811211},
            {-0.011233545654262357, -0.3837152860337998, -0.9233831202247704},
            {0.20127227718945545, -0.6167069331541075, -0.7610269568383411},
            {-0.33385623713600154, 0.5646257246743958, -0.7548097799851982},
            {0.6592605314439111, 0.16791756326874852, 0.7329251282540243},
            {-0.6520372004226689, 0.050647336120163394, 0.7564934478294573},
            {-0.9745100213917088, 0.054802438566884576, -0.21754749121572114},
            {-0.12567072901033016, -0.7058978202896586, -0.6970761329871517},
            {0.9896482736210108, 0.08555892991024444, -0.1152213696827403},
            {0.3586069294690386, 0.46180443817969513, 0.8112568834927224},
            {0.4862676219395959, -0.40165553856926844, -0.7760261775158371},
            {0.5278198968796122, -0.14555381029652395, 0.8367916376052996},
            {-0.37813556199476905, -0.5527718513423284, 0.7426013581447821},
            {0.6766172283858719, 0.3248687703868807, -0.6607945280332891},
            {-0.9195130221696665, 0.3906892625975431, -0.04310106902844212},
            {0.6572728874024379, 0.4780026704929967, 0.582671261078857},
            {0.840123999529105, -0.07678500280071715, 0.5369317729098496},
            {-0.9298696238513506, -0.3649955540650956, -0.04605136427144934},
            {0.8661087439416011, 0.38639032302877574, -0.3171090694660444},
            {-0.8302794021333543, 0.4374994113208041, -0.34529752314059486},
            {-0.755130365266103, 0.3605487336204012, 0.5475241931986267},
            {-0.9275969070598432, 0.2378862892184003, 0.2880522373023903},
            {-0.7585445320948411, 0.6014632184605133, 0.25070338982179685},
            {0.7463510447739291, 0.6148478177608935, 0.25479850658811104},
            {0.6309463438036885, -0.4288216735824624, 0.646543643930318},
            {-0.8933006644998362, -0.20724823971259992, -0.39882588925517326},
            {0.5990173380673551, 0.6550909780891538, -0.46047153996842816},
            {-0.7022934653803924, 0.7039298456634127, -0.10614452820698608},
            {0.43651796442467233, 0.7563084531343232, 0.48728799539092693},
            {0.025943616054863054, 0.658461051301219, -0.7521675163853404},
            {-0.5230577515327801, 0.682537455091873, 0.5104441310840806},
            {0.7356795216960477, 0.6665241544361208, -0.1205039124273108},
            {-0.5494539502456132, 0.7219806961082649, -0.4205285139042495},
            {-0.8649042575730351, -0.07362188638512746, 0.4965082507644082},
            {0.24510529754475216, 0.8229667718730731, -0.5124930102043461},
            {-0.4949624364217464, 0.8481578670632546, 0.18878670257769542},
            {0.5269750929451006, 0.8332549917075471, 0.16728230692442733},
            {-0.2025396229501471, 0.8397088464501642, -0.5038519170634828},
            {-0.20951693371036964, 0.8611549782414382, 0.4631573792336606},
            {0.43648892205207485, 0.8682044982699255, -0.23600502136540413},
            {-0.36814932017635515, 0.911738933164017, -0.18220372061686266},
            {0.1306400063663647, 0.9132052119800688, 0.38599148895932134},
            {-0.004545143110309872, 0.9632974572090097, -0.2683977470262428},
            {-0.15497517983147954, 0.9799300121102036, 0.12537888578982162},
            {0.19286793243064881, 0.9808598209135229, 0.026757659789653596},
        }) do
            add(v[1], v[2], v[3]);
        end
    end
    assert(#t * 2 == nSides, "Unsupported die mesh.");
    for i = #t, 1, -1 do
        local v = t[i];
        add(-v[1], -v[2], -v[3]);
    end
    return t;
end

--[[!
@fqxn CFS.Windows.Architect.DieMesh.dot
@desc Returns the scalar product of two vectors.
!]]
local function dot(a, b)
    return a[1]*b[1] + a[2]*b[2] + a[3]*b[3];
end

--[[!
@fqxn CFS.Windows.Architect.DieMesh.clip
@desc Intersects a face polygon with one half plane.
!]]
local function clip(tPoints, a, b, c)
    local tResult = {};
    local p = tPoints[#tPoints];
    local h = a*p[1] + b*p[2] - c;
    for _, q in ipairs(tPoints) do
        local k = a*q[1] + b*q[2] - c;
        if ((k > 0) ~= (h > 0)) then
            local f = h / (h - k);
            tResult[#tResult + 1] = {p[1] + f*(q[1]-p[1]), p[2] + f*(q[2]-p[2])};
        end
        if (k <= 0) then tResult[#tResult + 1] = q; end
        p, h = q, k;
    end
    return tResult;
end

--[[!
@fqxn CFS.Windows.Architect.DieMesh.get
@desc Returns a mesh with a stable orientation for each result and a common bounding radius.
!]]
function DieMesh.get(nSides)
    if (_tCache[nSides]) then return _tCache[nSides]; end
    local tNormals = normals(nSides);
    local tMesh = {radius = 0};
    for i, v in ipairs(tNormals) do
        local a = math.atan(v[1], v[3]);
        local b = math.asin(v[2]);
        local u = {math.cos(a), 0, -math.sin(a)};
        local w = {-math.sin(a)*v[2], math.cos(b), -math.cos(a)*v[2]};
        local tPoints = {{-4,-4},{4,-4},{4,4},{-4,4}};

        for j, q in ipairs(tNormals) do
            if (i ~= j) then
                local x, y, c = dot(u,q), dot(w,q), 1-dot(v,q);
                if (x*x + y*y > 0.000001) then

                    tPoints = clip(tPoints, x, y, c);
                end
            end
        end
        local tFace = {normal = v, u = u, w = w, yaw = -a, pitch = b};
        for j, p in ipairs(tPoints) do
            local r = {};
            for n = 1, 3 do r[n] = v[n] + p[1]*u[n] + p[2]*w[n]; end
            tMesh.radius = math.max(tMesh.radius, math.sqrt(dot(r,r)));
            local vLast = tFace[#tFace];
            if (not vLast or math.abs(vLast[1]-r[1])+math.abs(vLast[2]-r[2])+math.abs(vLast[3]-r[3]) > 0.000001) then
                tFace[#tFace+1] = r;
            end
        end
        local vFirst, vLast = tFace[1], tFace[#tFace];
        if (math.abs(vLast[1]-vFirst[1])+math.abs(vLast[2]-vFirst[2])+math.abs(vLast[3]-vFirst[3]) < 0.000001) then
            table.remove(tFace);
        end
        if (nSides == 4) then
            -- A tetrahedron is read at the vertex opposite its base.
            tFace.yaw, tFace.pitch = tFace.yaw + math.pi, -tFace.pitch;
        end
        -- Use the planar area centroid, including for kites and irregular facets.
        local nArea, nU, nW = 0, 0, 0;
        local q = tPoints[#tPoints];
        for _, p in ipairs(tPoints) do
            local k = q[1]*p[2] - q[2]*p[1];
            nArea = nArea + k;
            nU, nW = nU + (q[1]+p[1])*k, nW + (q[2]+p[2])*k;
            q = p;
        end
        local c = {};
        for j = 1, 3 do c[j] = v[j] + (u[j]*nU+w[j]*nW)/(3*nArea); end
        tFace.center = c;
        tFace.inset = math.huge;
        local nAngle = 0;
        local nBest = -math.huge;
        for k, p in ipairs(tFace) do
            local r = tFace[k%#tFace+1];
            local dx, dy, dz = r[1]-p[1], r[2]-p[2], r[3]-p[3];
            local d = {p[1]-c[1], p[2]-c[2], p[3]-c[3]};
            local nDistance = dot(d,d) - (dx*d[1]+dy*d[2]+dz*d[3])^2/(dx*dx+dy*dy+dz*dz);
            tFace.inset = math.min(tFace.inset, math.sqrt(nDistance));
            -- Aim at the pyramid apex or the unique vertex opposite the polar edge.
            local nScore = (v[3] >= 0 and 1 or -1)*p[3];
            if (nSides == 24) then
                nScore = math.max(math.abs(p[1]),math.abs(p[2]),math.abs(p[3]));
            elseif (nSides == 20 and math.abs(v[3]) > 0.5 and math.abs(v[3]) < 0.99) then
                nScore = -nScore;
            elseif (nSides == 12 and math.abs(v[3]) < 0.99) then
                nScore = -nScore;
            elseif (math.abs(v[3]) > 0.99) then
                nScore = -dot(d,w);
            end
            if (nSides ~= 6 and nScore > nBest + 1e-9) then
                nBest, nAngle = nScore, math.atan(dot(d,u), -dot(d,w));
            end
        end
        if (nSides == 100) then
            -- Radial lettering around the two poles, with the polar labels horizontal.
            local nSign = v[3] >= 0 and 1 or -1;
            nAngle = math.abs(v[3]) > 0.999999 and 0 or math.atan(nSign*u[3], -nSign*w[3]);
        elseif (nSides == 12) then
            local tTurns = {0,2,-2,-2,-2,0,0,2,-2,2,-2,0};
            nAngle = nAngle + tTurns[i]*math.pi/5;
        elseif (nSides == 20 and i == 1) then
            nAngle = nAngle - 2*math.pi/3;
        end
        local ca, sa = math.cos(nAngle), math.sin(nAngle);
        for j = 1, 3 do u[j], w[j] = ca*u[j]+sa*w[j], ca*w[j]-sa*u[j]; end
        tMesh[i] = tFace;
    end
    -- Share the actual hull vertices with the tabletop contact solver.
    tMesh.vertices = {};
    local tSeen = {};
    for _, tFace in ipairs(tMesh) do
        for _, v in ipairs(tFace) do
            local sKey = string.format("%d,%d,%d",math.floor(v[1]*1e8+0.5),
                math.floor(v[2]*1e8+0.5),math.floor(v[3]*1e8+0.5));
            if (not tSeen[sKey]) then
                tSeen[sKey] = true;
                tMesh.vertices[#tMesh.vertices+1] = v;
            end
        end
    end
    _tCache[nSides] = tMesh;
    return tMesh;
end

return DieMesh;
