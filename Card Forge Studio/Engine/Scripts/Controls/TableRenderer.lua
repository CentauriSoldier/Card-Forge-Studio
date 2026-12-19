--[[!
@fqxn CardForgeEngine.Controls.TableRenderer
@desc Render the saved seating polygon and its contents in board units, Y up.
    The bridge supplies a quad. Its matrix carries a face basis and the camera.
!]]
local wx = require("wx");
local GL = require("OpenGL");
local Mesh = require("Windows.Architect.DieMesh");
local TableRenderer = {};

local _sVertex = [[#version 330 core
layout(location=1) in vec2 aUV;
uniform mat4 uTransform;
uniform vec4 uEffect;
out vec3 world, normal, eye;
out vec2 uv;
flat out float mode, roughness, tileTone;
const vec2 corners[4]=vec2[4](vec2(0,0),vec2(1,0),vec2(1,1),vec2(0,1));
void main(){
    vec4 origin=uTransform[0], right=uTransform[1], down=uTransform[2], camera=uTransform[3];
    // Nine instances per tile, in painter order: four side/bevel pairs and the top.
    tileTone=0.;
    if(origin.w==9.){
        int rowSize=int(origin.x);
        int tile=gl_InstanceID/9+int(down.x);
        int part=gl_InstanceID%9;
        ivec2 cell=ivec2(tile%rowSize,tile/rowSize)-ivec2(rowSize/2);
        float pitch=right.x, gap=right.y, bevel=right.z, thickness=right.w;
        float width=pitch-gap, y=origin.y;
        vec2 p=vec2(cell)*pitch+gap*.5;
        if(part==8){
            float inner=width-2.*bevel;
            origin=vec4(p.x+bevel,y,p.y+bevel,7.);
            right=vec4(inner,0.,0.,0.);
            down=vec4(0.,0.,inner,.86);
            tileTone=.24+.023*sin(float(12*cell.x+31*cell.y));
        }else{
            int side=part/2;
            vec2 edge=(corners[(side+1)%4]-corners[side])*width;
            p+=corners[side]*width;
            vec2 outward=vec2(edge.y,-edge.x)/width;
            float facing=dot(outward,camera.xy+vec2(0.,camera.z*sin(camera.w))-p);
            bool slope=(part%2)==1;
            if(facing+(slope ? camera.z*cos(camera.w)-y+bevel : 0.)<=0.){
                gl_Position=vec4(2.,2.,0.,1.);
                return;
            }
            origin=vec4(p.x,y-(slope ? bevel : thickness),p.y,slope ? 8. : 0.);
            right=vec4(edge.x,0.,edge.y,2.*bevel/width);
            down=slope ? vec4(-outward.x*bevel,bevel,-outward.y*bevel,.75)
                       : vec4(0.,thickness-bevel,0.,.95);
        }
    }
    mode=origin.w;
    roughness=down.w;
    uv=aUV;
    if(mode==12. || mode==13.){
        // A camera-relative card, rotated about its vertical axis in flight.
        vec2 size=right.xy, screen=down.yz;
        vec2 p=(uv-.5)*size;
        float yaw=down.x, spin=right.z;
        float depth=p.x*sin(yaw);
        p.x*=cos(yaw);
        mat2 rot=mat2(cos(spin),sin(spin),-sin(spin),cos(spin));
        float k=1.+depth/(screen.y*1.65);
        vec2 pixel=origin.xy+rot*p/k;
        gl_Position=vec4((pixel/screen-.5)*vec2(2.,-2.),-.98,1.)*k;
        float h=uEffect.w;
        world=vec3((pixel.x-screen.x*.5)/screen.y, -depth/screen.y, pixel.y/screen.y-.86)*h*.42;
        eye=vec3(0.,h,0.);
        normal=vec3(sin(yaw)*cos(spin),cos(yaw),sin(yaw)*sin(spin));
        tileTone=right.w;
        mode=mode==12. ? 10. : 13.;
        return;
    }
    if(mode==1. || mode==6.) uv.x*=1.-uv.y;
    if(mode==8.) uv.x+=(.5-uv.x)*uv.y*right.w;
    world=origin.xyz+right.xyz*uv.x+down.xyz*uv.y;
    normal=normalize(cross(down.xyz,right.xyz));
    vec3 aim=vec3(camera.x,0.,camera.y);
    float s=sin(camera.w), c=cos(camera.w);
    vec3 axis=vec3(0.,c,s);
    eye=aim+axis*camera.z;
    vec3 d=world-aim;
    float depth=camera.z-dot(axis,d);
    // Infinite far plane. Scale the near plane with the camera distance.
    gl_Position=vec4(d.x*uEffect.x,(d.y*s-d.z*c)*uEffect.y,depth-camera.z*.08,depth);
    if(mode==1.) uv.y*=right.w;
    if(mode==10.) tileTone=right.w;
}
]];
local _sFragment = [[#version 330 core
uniform sampler2D uTexture;
uniform vec4 uTint, uEffect;
in vec3 world, normal, eye;
in vec2 uv;
flat in float mode, roughness, tileTone;
out vec4 color;
void main(){
    float h=uEffect.w;
    vec3 light=vec3(-.22*h,h,-.28*h)-world;
    vec3 l=normalize(light), v=normalize(eye-world);
    vec3 n=dot(normal,v)<0.?-normal:normal;
    float falloff=h*h/dot(light,light);
    float diffuse=max(0.,dot(n,l));
    float shine=pow(max(0.,dot(n,normalize(l+v))),mix(145.,10.,roughness));
    vec3 base=mode==7. ? vec3(1.,.91,.85)*tileTone : uTint.rgb;
    float a=uTint.a;
    if(mode==13.){
        float coverage=texture(uTexture,uv).a;
        if(coverage<.01) discard;
        color=vec4(0.,0.,0.,a*coverage);
        return;
    }
    if(mode==10.){
        vec4 art=texture(uTexture,uv);
        if(art.a<.01) discard;
        base*=art.rgb;
        a*=art.a;
        // The surface coat reflects the fixed overhead light. Keep ink
        // readable by limiting the peak and softening the edge of the glint.
        float alignment=max(0.,dot(n,normalize(l+v)));
        float coat=pow(alignment,mix(110.,5.,roughness));
        shine=tileTone*(.72*shine+.28*coat);
    }else if(mode==11.){
        float lines=world.y/(.30*64./25.4);
        // Light scattered by the paper edges, with fine layers fading at distance.
        diffuse=.38+.62*diffuse;
        base*=.92+.08*cos(lines*6.283185)*max(0.,1.-fwidth(lines));
        base*=.82+.18*smoothstep(0.,.14,uv.y);
    }else if(mode==1. || mode==2.){
        vec2 coord=world.xz+vec2(0.,world.y);
        float grain=dot(texture(uTexture,1.-abs(mod(coord/1850.+.5,2.)-1.)).rgb,vec3(.30,.56,.14));
        base*=.55+grain*1.18;
        if(mode==1.){
            float edge=uv.y/h;
            base*=mix(.49,1.,smoothstep(.012,.017,edge));
            base+=vec3(.37,.24,.10)*(1.-smoothstep(.0006,.002,abs(edge-.012)));
        }
    }else if(mode==7. || mode==8.){
        vec2 coord=world.xz/3300.+.5;
        float stone=texture(uTexture,1.-abs(mod(coord,2.)-1.)).r;
        base*=.65+.85*stone;
        shine*=.24;
    }else if(mode==3.){
        a*=texture(uTexture,uv).r;
        if(a<.01) discard;
    }else if(mode==4.){
        vec2 q=abs(uv-.5);
        a*=1.-smoothstep(.28,.5,max(q.x,q.y));
        if(a<.01) discard;
        color=vec4(0.,0.,0.,a);
        return;
    }else if(mode==14.){
        vec2 q=min(uv,1.-uv);
        float edge=min(q.x,q.y);
        float corner=abs(q.x+q.y-.07);
        if(abs(edge-.009)>.0035 && abs(edge-.021)>.0018 && corner>.005) discard;
        base*=.8+.2*cos(150.*edge);
    }else if(mode==5.){
        vec2 q=abs(uv-.5);
        float edge=max(q.x,q.y);
        base*=.72+.35*smoothstep(.45,.47,edge);
        base+=vec3(.45,.31,.15)*(1.-smoothstep(.003,.009,abs(edge-.475)));
    }
    vec3 radiance=base*(.18+.94*diffuse)+vec3(shine*.32*(1.-roughness));
    color=vec4(uEffect.z*vec3(1.,.957,.896)*sqrt(falloff)*radiance,a);
}
]];

-- Build one reusable coverage mask per distinct caption.
local function label(oRenderer,s)
    local dc = wx.wxMemoryDC();
    local font = wx.wxFont(14,wx.wxFONTFAMILY_SWISS,wx.wxFONTSTYLE_NORMAL,wx.wxFONTWEIGHT_BOLD);
    local probe = wx.wxBitmap(1,1);
    dc:SelectObject(probe);
    dc:SetFont(font);
    local w,h = dc:GetTextExtent(s);
    w,h = math.min(2048,w+4),h+4;
    local bitmap = wx.wxBitmap(w,h);
    dc:SelectObject(bitmap);
    dc:SetBackground(wx.wxBLACK_BRUSH);
    dc:Clear();
    dc:SetFont(font);
    dc:SetTextForeground(wx.wxWHITE);
    dc:DrawText(s,2,2);
    dc:SelectObject(wx.wxNullBitmap);
    dc:delete();
    font:delete();
    probe:delete();
    local image = bitmap:ConvertToImage();
    local data = image:GetData();
    image:delete();
    bitmap:delete();
    return {texture=oRenderer:createTexture(w,h,data),w=w,h=h};
end

local function color(s)
    return {tonumber(s:sub(2,3),16)/255,tonumber(s:sub(4,5),16)/255,tonumber(s:sub(6,7),16)/255,1};
end

-- Map the print profile's finished outline onto the same bounds as the cropped image.
local function cutEdges(id)
    local format = require("Architect.Decks").format({profile=id});
    if (not format or not format.profile) then return; end
    local profile = format.profile;
    local axes = require("PrintOverlays").measure(profile);
    local x,z = axes[1][2],axes[2][2];
    local edges = {};
    local px,pz,mx,mz;
    local function point(u,v)
        return (u-x[1])/(x[2]-x[1])-.5,(v-z[1])/(z[2]-z[1])-.5;
    end
    local function line(u,v)
        if (px and (math.abs(px-u)+math.abs(pz-v)>1e-6)) then
            local a,b = point(px,pz);
            edges[#edges+1] = {a,b,point(u,v)};
        end
        px,pz = u,v;
    end
    for _,op in ipairs(profile.Trim) do
        local kind,u,v,w,h = table.unpack(op);
        if (kind=="M") then
            px,pz,mx,mz = u,v,u,v;
        elseif (kind=="L") then line(u,v);
        elseif (kind=="C") then
            local a,b = px,pz;
            for i=1,8 do
                local t,r = i/8,1-i/8;
                line(a*r^3+3*u*r*r*t+3*w*r*t*t+op[6]*t^3,
                    b*r^3+3*v*r*r*t+3*h*r*t*t+op[7]*t^3);
            end
        elseif (kind=="Z") then line(mx,mz);
        else
            local rx,rz = op[6] or w/2,op[6] or h/2;
            px,pz = nil,nil;
            for j=0,3 do
                local cx = u+((j==0 or j==3) and w-rx or rx);
                local cz = v+(j<2 and h-rz or rz);
                for i=0,8 do
                    local angle = (j+i/8)*math.pi/2;
                    line(cx+rx*math.cos(angle),cz+rz*math.sin(angle));
                    if (j==0 and i==0) then mx,mz=px,pz; end
                end
            end
            line(mx,mz);
        end
    end
    return edges;
end

function TableRenderer.create(canvas,pRoot)
    local renderer = GL.create(canvas:GetHandle());
    local room,program,white,overlay;
    local images = {};
    local labels,textures,outlines = {},{},{};
    local ok,err = pcall(function()
        room = CardForgeEngine.GameRoom();
        program = renderer:createProgram(_sVertex,_sFragment);
        overlay = renderer:createProgram(GL.VertexShader,GL.FragmentShader);
        white = renderer:createTexture(1,1,string.char(255,255,255,255));
    end);
    if (not ok) then renderer:close(); error(err); end
    local function texture(path)
        if (not path) then return white; end
        if (not textures[path]) then
            local image = wx.wxImage(pRoot.."/"..path,wx.wxBITMAP_TYPE_PNG);
            assert(image:IsOk(),"Cannot load "..path);
            textures[path] = renderer:createTexture(image:GetWidth(),image:GetHeight(),image:GetData());
            image:delete();
        end
        return textures[path];
    end

    local function upload(key,image)
        if (not textures[key]) then
            local width,height = image:GetWidth(),image:GetHeight();
            local alpha = image:HasAlpha() and image:GetAlpha() or nil;
            textures[key] = renderer:createTexture(width,height,image:GetData(),alpha);
            images[key] = {width=width,height=height,alpha=alpha};
        end
    end

    local function coating(card)
        local finish = card.finish;
        local rough = finish=="Gloss" and .18 or finish=="Satin" and .48 or .78;
        return rough,rough==.78 and .2 or (card.strength or 55)/100;
    end
    local pick,boardPick;
    local preview;
    -- Only enlarge the return boundary. Entering the preferred rectangle
    -- moves the preview immediately, leaving it takes a little extra travel.
    local function avoidPointer(rect,x,y)
        local gap = rect.away and math.min(12,rect.w*.03) or 0;
        return x>=rect.left-gap and x<rect.left+rect.width+gap
            and y>=rect.top-gap and y<rect.top+rect.height+gap;
    end
    local function previewMoves(x,y)
        return preview and avoidPointer(preview,x,y)~=preview.away;
    end
    local motions,origins = {},{};
    local function render(plan,view,bRead)
        pick,boardPick = nil,nil;
        local w,h = canvas:GetClientSizeWH();
        if (w<2 or h<2) then return; end
        local surface = room.getPlaySurface(plan);
        local light,wood = surface.Light,surface.Material;
        local outline = surface.Outline;
        local focal = h*1.65;
        local tilt = math.rad(view.angle);
        local x,z = (plan.minX+plan.maxX)/2,(plan.minY+plan.maxY)/2;
        local width,depth = plan.maxX-plan.minX,plan.maxY-plan.minY;
        if (view.home) then
            local area = plan.areas[plan.home];
            x,z,width,depth = area.x,area.y,area.w,area.h;
        end
        -- Fit the play surface above the fan even before the first draw.
        local roomHeight = h*(1-(view.margin or 0));
        local dist = (focal*math.max(width/w,depth/roomHeight)/.91+depth*.5*math.sin(tilt))/view.zoom;
        x,z = x-view.panX*dist/focal,z-(view.panY-(h-roomHeight)/2)*dist/(focal*math.cos(tilt));
        origins = {};
        local boxes,held = {},{};
        local drop = view.drop;
        local progress = drop and math.max(0,(view.now-drop.start)/.30) or 1;
        local landing;
        local function bounds(o,mx,mz,c,s,a,b,y,top,key,visible,card)
            boxes[#boxes+1] = {o,mx,mz,c,s,a,b,y,top,key,visible,card};
        end
        -- Intersect the last frame's camera ray with each oriented solid.
        pick = function(sx,sy)
            local u,v = (sx-w/2)/focal,(sy-h/2)/focal;
            local ct,st = math.cos(tilt),math.sin(tilt);
            local dy,dz = -ct-v*st,v*ct-st;
            local picked;
            local nearest,hit,preview = math.huge,nil,nil;
            for _,box in ipairs(boxes) do
                local o,mx,mz,c,s,a,b,y,top = table.unpack(box);
                local dx,d = x-mx,z+dist*st-mz;
                local near,far = .04*dist,nearest;
                local function clip(origin,dir,lo,hi)
                    if (math.abs(dir)<1e-10) then return origin>=lo and origin<=hi; end
                    local l,r = (lo-origin)/dir,(hi-origin)/dir;
                    near,far = math.max(near,math.min(l,r)),math.min(far,math.max(l,r));
                    return near<=far;
                end
                if (clip(dist*ct,dy,y,top) and clip(c*dx+s*d,c*u+s*dz,-a/2,a/2)
                    and clip(c*d-s*dx,c*dz-s*u,-b/2,b/2)) then
                    local image = images[box[10]];
                    local opaque = true;
                    if (image and image.alpha) then
                        local rx,rz = dx+near*u,d+near*dz;
                        local col = math.floor(((c*rx+s*rz)/a+.5)*image.width);
                        local row = math.floor(((c*rz-s*rx)/b+.5)*image.height);
                        local i = math.max(0,math.min(row,image.height-1))*image.width
                            +math.max(0,math.min(col,image.width-1))+1;
                        opaque = image.alpha:byte(i)>=128;
                    end
                    if (opaque) then
                        picked = box[12];
                        nearest,hit,preview = near,o,box[11] and image and box[10] or nil;
                    end
                end
            end
            return hit,preview,picked;
        end
        local effect = {2*focal/w,2*focal/h,view.light or light.Intensity,light.Height};
        renderer:beginFrame(w,h,0,0,0,true,view.samples or 4);
        local function face(mode,tex,tint,rough,ox,oy,oz,rx,ry,rz,dx,dy,dz,span)
            renderer:draw(program,tex or white,{
                ox,oy,oz,mode,rx,ry,rz,span or 0,dx,dy,dz,rough,x,z,dist,tilt
            },tint,effect);
        end

        -- One bed and one instanced tile grid. Chunk exceptionally large rooms
        -- on whole tile boundaries to respect the bridge's instance limit.
        local floor = surface.Floor;
        local stone = texture(floor.Texture);
        local r = floor.Extent;
        face(0,nil,{.085,.073,.061,1},1,-r,floor.Y-floor.Thickness,-r,2*r,0,0,0,0,2*r);
        local nSide = 2*floor.Count;
        local nTiles = nSide*nSide;
        local nChunk = math.floor(1048576/9);
        for first=0,nTiles-1,nChunk do
            renderer:drawBatch(program,stone,{
                nSide,floor.Y,0,9,floor.Pitch,floor.Gap,floor.Bevel,floor.Thickness,
                first,0,0,0,x,z,dist,tilt
            },{.21,.185,.16,1},effect,9*math.min(nChunk,nTiles-first));
        end

        -- A common world-space texture covers seats, shared space and unused gaps.
        local grain,tint = texture(wood.Texture),color(wood.Color);
        local cx,cz = (plan.minX+plan.maxX)/2,(plan.minY+plan.maxY)/2;
        for pass=1,2 do
            for i,p in ipairs(outline) do
                local q = outline[i%#outline+1];
                local dx,dz = q[1]-p[1],q[2]-p[2];
                local length = math.sqrt(dx*dx+dz*dz);
                local facing = dz*(x-p[1])-dx*(z+dist*math.sin(tilt)-p[2]);
                if (length>.001 and (pass==2 or facing>0)) then
                    if (pass==1) then
                        face(2,grain,tint,.7,p[1],0,p[2],dx,0,dz,0,-surface.Thickness,0);
                    else
                        local a,b = cx-p[1],cz-p[2];
                        face(1,grain,tint,wood.Roughness,p[1],0,p[2],dx,0,dz,a,0,b,math.abs(dx*b-dz*a)/length);
                    end
                end
            end
        end

        local function mask(s)
            labels[s] = labels[s] or label(renderer,s);
            return labels[s];
        end
        local function draw(o,area,px,pz,base,pool)
            local t = o.getTransform();
            local c,s = math.cos(area.angle),math.sin(area.angle);
            local a,b = t.Width,t.Depth;
            local dx,dz = px+t.X,pz+t.Z;
            local ox,oz = area.x+c*dx-s*dz,area.y+s*dx+c*dz;
            local y = base+t.Y;
            local top = y+t.Height;
            local kind = o.getKind();
            if (kind=="Hand") then
                if (view.viewer and view.viewer>0 and view.viewer==o.getSeat()) then
                    local permitted = o.allows("View",view.viewer,area.source.name);
                    for _,item in ipairs(o.getHandCards()) do
                        local side = permitted and item.instance.isFaceUp() and "front" or "back";
                        if (view.request and not textures[item.keys[side]]) then
                            view.request(item,item.keys[side],side);
                        end
                        held[#held+1] = {hand=o,card=item,side=side};
                    end
                end
                return;
            end
            local sides = tonumber(kind:match("^D(%d+)$"));
            local mat = pool or o.getMaterial();
            local function plane(mode,tex,rgb,w1,d1,height,mx,mz)
                face(mode,tex,rgb,mat.Roughness,(mx or ox)-(c*w1-s*d1)/2,height,(mz or oz)-(s*w1+c*d1)/2,
                    c*w1,0,s*w1,-s*d1,0,c*d1);
            end
            local style = o.getPresentation();
            local guide = style.Guide~="Hidden" and (style.Guide~="Dragging" or view.grip);
            local multi = kind=="PlayArea";
            local rim = style.Border;
            if (multi and guide or rim and rim~="None") then
                local tint = multi and {.26,.61,.54,1} or rim=="Silver" and {.77,.83,.87,1}
                    or rim=="Copper" and {.85,.39,.20,1} or {.97,.71,.32,1};
                plane(14,nil,tint,a,b,y+.25);
            end
            if (not guide and kind=="Discard") then top=y+.12; end
            if (t.Height>0 and guide) then
                local deck = (kind=="Deck" or kind=="Discard") and o.getDeck();
                local height = top-base+(deck and deck.getCardCount()*.30*64/25.4 or 0);
                local f = math.min(.25,height/light.Height);
                plane(4,nil,{0,0,0,.58},a*1.22,b*1.22,base,
                    ox+(ox+.22*light.Height)*f,oz+(oz+.28*light.Height)*f);
                local rgb = color(mat.Color);
                if (sides) then
                    local mesh = Mesh.get(sides);
                    local k = t.Height*.48/mesh.radius;
                    local axis = mesh[1];
                    local function dot(u,v)
                        return u[1]*v[1]+u[2]*v[2]+u[3]*v[3];
                    end
                    local function rotate(v)
                        local i,j = dot(v,axis.u),dot(v,axis.w);
                        return c*i-s*j,(sides==4 and -1 or 1)*dot(v,axis.normal),s*i+c*j;
                    end
                    local function point(v)
                        local i,j,l = rotate(v);
                        return ox+i*k,y+k+j*k,oz+l*k;
                    end
                    for number,facet in ipairs(mesh) do
                        local nx,ny,nz = rotate(facet.normal);
                        local ex,ey,ez = point(facet.center);
                        if (nx*(x-ex)+ny*(dist*math.cos(tilt)-ey)+nz*(z+dist*math.sin(tilt)-ez)>0) then
                            for j,p in ipairs(facet) do
                                local ax,ay,az = point(p);
                                local bx,by,bz = point(facet[j%#facet+1]);
                                face(6,nil,rgb,mat.Roughness,ex,ey,ez,ax-ex,ay-ey,az-ez,bx-ex,by-ey,bz-ez);
                            end
                            local glyph = mask(tostring(number));
                            local size = facet.inset*k*1.56/math.max(glyph.w,glyph.h);
                            local ux,uy,uz = rotate(facet.u);
                            local vx,vy,vz = rotate(facet.w);
                            local m,n = size*glyph.w,size*glyph.h;
                            face(3,glyph.texture,color(mat.Marks),1,ex-(ux*m+vx*n)/2,ey-(uy*m+vy*n)/2,
                                ez-(uz*m+vz*n)/2,ux*m,uy*m,uz*m,vx*n,vy*n,vz*n);
                        end
                    end
                else
                    local tex = mat.Texture=="Wood" and grain or nil;
                    local function side(i,j,u,v)
                        local eyeX,eyeZ = x-ox,z+dist*math.sin(tilt)-oz;
                        if (v*(eyeX*c+eyeZ*s-i)-u*(eyeZ*c-eyeX*s-j)<=0) then return; end
                        face(tex and 2 or 0,tex,rgb,mat.Roughness,ox+c*i-s*j,top,oz+s*i+c*j,
                            c*u-s*v,0,s*u+c*v,0,-t.Height,0);
                    end
                    side(-a/2,-b/2,a,0);
                    side(a/2,-b/2,0,b);
                    side(a/2,b/2,-a,0);
                    side(-a/2,b/2,0,-b);
                    if (o.getPurpose()=="Play") then rgb={.12,.36,.30,1};
                    elseif (o.getPurpose()=="Reserved") then rgb={.14,.15,.17,1}; end
                    plane(tex and 2 or 5,tex,rgb,a,b,top);
                end
            end
            local pile = kind=="Deck" or kind=="Discard";
            local offset = drop and progress<1 and drop.pile==o and drop.card==o.getTopCard() and 1 or 0;
            local heldOnBoard = view.grip and view.grip.board and view.grip.hand==o;
            local card = pile and not heldOnBoard and o.getTopCard(offset);
            local item = offset==1 and drop.card or card;
            local turn = area.angle+(item and item.rotation or 0)*math.pi/4;
            local cc,ss = math.cos(turn),math.sin(turn);
            local function solid(card,count,ox,oz,c,s,bottom,k,hidden)
                local geometry = card.mesh.getGeometry();
                local upper = geometry.Faces[1];
                local exposed = hidden and "Back" or upper.Material;
                local rough,strength = coating(card);
                local key = geometry.Materials[exposed].Texture;
                if (view.request and not textures[key]) then
                    view.request(card,key,exposed:lower());
                end
                local thickness = upper.Vertices[1].Y-geometry.Faces[2].Vertices[1].Y;
                local height = bottom+count*thickness;
                local corner = upper.Vertices[1];
                bounds(o,ox,oz,c,s,2*k*math.abs(corner.X),2*k*math.abs(corner.Z),bottom,height,key,not hidden and exposed=="Front",card);
                local function vertex(v)
                    return ox+k*(c*v.X-s*v.Z),bottom+(v.Y-geometry.Faces[2].Vertices[1].Y)*count,oz+k*(s*v.X+c*v.Z);
                end
                local id = card.style and card.style.profile;
                local cut = id and id~="" and textures[key];
                if (cut) then
                    if (outlines[id]==nil) then outlines[id] = cutEdges(id) or false; end
                    cut = outlines[id];
                end
                for i,surfaceFace in ipairs(geometry.Faces) do
                    -- The overhead camera cannot see the underside. A square bottom
                    -- would fill in the transparent corners of a trimmed face.
                    if (cut and i>1) then break; end
                    local v = surfaceFace.Vertices;
                    local m = geometry.Materials[i<=2 and exposed or surfaceFace.Material];
                    local art = i==1 and textures[key] or nil;
                    local rgb = art and {1,1,1,1} or {m.R/255,m.G/255,m.B/255,1};
                    local ax,ay,az = vertex(v[1]);
                    local bx,by,bz = vertex(v[i==1 and 4 or 2]);
                    local dx1,dy1,dz1 = vertex(v[i==1 and 2 or 4]);
                    if (i==2) then
                        ax,ay,az,dx1,dy1,dz1 = dx1,dy1,dz1,ax,ay,az;
                        bx,by,bz = vertex(v[3]);
                    end
                    face(i>2 and 11 or 10,art,rgb,i==1 and rough or .78,ax,ay,az,
                        bx-ax,by-ay,bz-az,dx1-ax,dy1-ay,dz1-az,i==1 and strength or .2);
                end
                if (cut) then
                    local width,depth = 2*k*math.abs(corner.X),2*k*math.abs(corner.Z);
                    local m = geometry.Materials.Edge;
                    local paper = {m.R/255,m.G/255,m.B/255,1};
                    for _,edge in ipairs(cut) do
                        local u,v = edge[1]*width,edge[2]*depth;
                        local du,dv = edge[3]*width-u,edge[4]*depth-v;
                        face(11,nil,paper,.78,ox+c*u-s*v,height,oz+s*u+c*v,
                            c*du-s*dv,0,s*du+c*dv,0,bottom-height,0);
                    end
                end
                return height;
            end
            if (t.Height>0 or pile or multi) then bounds(o,ox,oz,c,s,a,b,y,top); end
            if (card) then
                local viewer = plan.areas[view.viewer or 0];
                local permitted = o.allows("View",view.viewer or 0,viewer and viewer.source.name or "");
                top = solid(card,o.getDeck().getCardCount()-offset,ox,oz,cc,ss,top,1,not permitted);
            end
            local function project(item,ox,oz,cc,ss,top,offset,id)
                local viewer = plan.areas[view.viewer or 0];
                local visible = item.instance.isFaceUp() and o.allows("View",view.viewer or 0,viewer and viewer.source.name or "");
                local cos,sin = math.cos(tilt),math.sin(tilt);
                local depth = dist-top*cos-(oz-z)*sin;
                if (depth>dist*.04) then
                    local k = focal/depth;
                    local corner = item.mesh.getGeometry().Faces[1].Vertices[1];
                    origins[id] = {X=w/2+(ox-x)*k,Y=h/2+((oz-z)*cos-top*sin)*k,
                        Scale=2*math.abs(corner.Z)*k,Angle=math.atan(ss*cos,cc),
                        Flip=visible and 0 or math.pi};
                    if (offset==1) then
                        local side = visible and "front" or "back";
                        if (view.request and not textures[item.keys[side]]) then view.request(item,item.keys[side],side); end
                        landing = {card=item,side=side,aspect=math.abs(corner.X/corner.Z),goal=origins[id]};
                    end
                end
            end
            if (card or offset==1) then project(item,ox,oz,cc,ss,top,offset,o); end
            if (multi) then
                local viewer=plan.areas[view.viewer or 0];
                local permitted=o.allows("View",view.viewer or 0,viewer and viewer.source.name or "");
                for _,slot in ipairs(o.getPositions()) do
                    local v=slot.card;
                    local mx,mz=ox+c*slot.x-s*slot.z,oz+s*slot.x+c*slot.z;
                    local rot=area.angle+(v.rotation or 0)*math.pi/4;
                    local u,r=math.cos(rot),math.sin(rot);
                    local bottom=top+.45+slot.level*(.30*64/25.4+.05);
                    local flying=drop and drop.pile==o and drop.card==v and progress<1;
                    if (not heldOnBoard or view.grip.card~=v) then
                        local height=flying and bottom+.30*64/25.4 or solid(v,1,mx,mz,u,r,bottom,1,not permitted);
                        project(v,mx,mz,u,r,height,flying and 1 or 0,v);
                    end
                end
            end
            local children = o.getChildZones();
            local caption = o.getDisplayText();
            if (caption) then
                local glyph = mask(caption);
                local k = math.min(1.6,a*.92/glyph.w,b*.8/glyph.h);
                local offset = #children>0 and (b-glyph.h*k)*.46 or 0;
                plane(3,glyph.texture,{1,.95,.81,1},glyph.w*k,glyph.h*k,top+.1,ox+s*offset,oz-c*offset);
            end
            for _,child in ipairs(children) do
                local inherited = kind=="DicePool" and child.inherits() and o.getMaterial(true) or nil;
                draw(child,area,dx-a/2,dz-b/2,top,inherited);
            end
        end
        for i=0,plan.count do
            local area = plan.areas[i];
            if (area) then
                for _,o in ipairs(area.source.root.getChildZones()) do
                    draw(o,area,-area.w/2-area.left,-area.h/2-area.top,0);
                end
            end
        end
        -- A hand belongs to its profile, but its cards live in camera space.
        -- Hit-test resting slots so a lift cannot redirect hover to a neighbour.
        local active = {};
        local count = #held;
        local height = math.min(h*.29,w*.42);
        local widest = 0;
        for _,entry in ipairs(held) do
            local corner = entry.card.mesh.getGeometry().Faces[1].Vertices[1];
            entry.aspect = math.abs(corner.X/corner.Z);
            widest = math.max(widest,entry.aspect);
        end
        height = math.min(height,w*.65/math.max(.01,widest));
        local step = math.min(height*widest*.74,(w*.88-height*widest)/math.max(1,count-1));
        for i,entry in ipairs(held) do
            local offset = i-(count+1)/2;
            local u = offset/math.max(3,(count-1)/2);
            entry.x,entry.y = w/2+offset*step,h-height*(.55-.115*u*u);
            entry.angle = .19*u;
        end
        boardPick = pick;
        local lifted;
        for _,entry in ipairs(held) do
            local prior = motions[entry.card];
            if (prior and prior.up) then lifted,entry.pose = entry,prior.animator.getPose(); end
        end
        local function inside(entry,sx,sy,pose)
            local angle = pose and pose.Angle or entry.angle;
            local c,s = math.cos(angle),math.sin(angle);
            local dx,dy = sx-(pose and pose.X or entry.x),sy-(pose and pose.Y or entry.y);
            local size = pose and pose.Scale or height;
            local u,v = (dx*c+dy*s)/(size*entry.aspect)+.5,(dy*c-dx*s)/size+.5;
            if (u<0 or u>=1 or v<0 or v>=1) then return false; end
            local image = images[entry.card.keys[entry.side]];
            return not image or not image.alpha or image.alpha:byte(
                math.floor(v*image.height)*image.width+math.floor(u*image.width)+1)>=128;
        end
        pick = function(sx,sy)
            for i=count,1,-1 do
                local entry = held[i];
                if (inside(entry,sx,sy)) then return entry.hand,entry.card; end
            end
            if (lifted and inside(lifted,sx,sy,lifted.pose)) then return lifted.hand,lifted.card; end
            return boardPick(sx,sy);
        end
        local hovered;
        local previous = preview;
        preview = nil;
        if (view.pointer and not view.grip and effect[3]>0) then
            local _,key = pick(view.pointer.x,view.pointer.y);
            hovered = key;
            local image = images[key];
            if (image) then
                local scale = math.min(h*.70/image.height,w*.43/image.width);
                local pw,ph = scale*image.width,scale*image.height;
                local preferred = view.previewSide=="Right" and w-pw-w*.025 or w*.025;
                preview = {left=preferred,top=(h-ph)/2,width=pw,height=ph,w=w,
                    away=previous and previous.left==preferred and previous.away};
                preview.away = avoidPointer(preview,view.pointer.x,view.pointer.y);
                local left = preview.away and w-pw-preferred or preferred;
                local transform = GL.transform(left+pw/2,h/2,pw,ph,0,0,w,h);
                renderer:draw(overlay,textures[key],transform,{1,1,1,1});
            end
        end
        lifted = nil;
        local moving = progress<1;
        local now = view.now or 0;
        local function paint(entry)
            local pose,card = entry.pose,entry.card;
            local side = entry.side;
            -- Undo the motion ease for the turn so the back stays visible in flight.
            local progress = 1-(pose.Flip/math.pi)^(1/3);
            local turn = math.min(1,math.max(0,(progress-.24)/.60));
            local angle = pose.Yaw or math.pi*(1-turn*turn*(3-2*turn));
            if (angle>math.pi/2) then side,angle = "back",angle-math.pi; end
            local art = textures[card.keys[side]];
            local rough,strength = coating(card);
            local width = pose.Scale*entry.aspect;
            local basis = {0,0,0,13,width,pose.Scale,pose.Angle,strength,angle,w,h,rough,0,0,0,0};
            basis[1],basis[2] = pose.X,pose.Y+pose.Scale*.025;
            renderer:draw(program,art or white,basis,{0,0,0,.38},effect);
            basis[2],basis[4] = pose.Y,12;
            renderer:draw(program,art or white,basis,art and {1,1,1,1} or {.28,.22,.19,1},effect);
        end
        for _,entry in ipairs(held) do
            local card = entry.card;
            local state = motions[card];
            local flight = view.flights and view.flights[card];
            local grabbed = view.grip and view.grip.card==card;
            local up = grabbed or hovered==card;
            local target = {X=entry.x,Y=entry.y-(up and height*.32 or 0),
                Scale=height*(up and 1.09 or 1),Angle=up and 0 or entry.angle,Flip=0};
            if (grabbed) then
                target.X,target.Y = view.grip.x,view.grip.y;
                view.grip.size = target.Scale;
                state = {animator=CardForgeEngine.CardAnimator(target)};
            elseif (not state) then
                local start = flight or target;
                state = {animator=CardForgeEngine.CardAnimator(start),time=now};
                if (flight) then
                    view.flights[card] = nil;
                    state.animator.moveTo(target,.50,math.min(h*.12,flight.Y*.35));
                end
            else
                state.animator.update(math.max(0,now-state.time));
                local old = state.target;
                if (old.X~=target.X or old.Y~=target.Y or old.Angle~=target.Angle or old.Scale~=target.Scale) then
                    state.animator.moveTo(target,.19);
                end
            end
            state.time,state.target,state.up = now,target,up;
            state.side = entry.side;
            active[card] = state;
            moving = moving or state.animator.isMoving();
            entry.pose = state.animator.getPose();
            if (up) then lifted = entry; else paint(entry); end
        end
        if (lifted) then paint(lifted); end
        if (view.grip and view.grip.board) then
            local grip = view.grip;
            local corner = grip.card.mesh.getGeometry().Faces[1].Vertices[1];
            paint({card=grip.card,side=grip.side,aspect=math.abs(corner.X/corner.Z),
                pose={X=grip.x,Y=grip.y,Scale=grip.size,Angle=grip.angle,Flip=0}});
        end
        if (landing) then
            local goal = landing.goal;
            local t = progress*progress*(3-2*progress);
            local arc = math.sin(progress*math.pi);
            local start = drop.angle or 0;
            local delta = (goal.Angle-start+math.pi)%(2*math.pi)-math.pi;
            landing.pose = {
                X=drop.x+(goal.X-drop.x)*t,Y=drop.y+(goal.Y-drop.y)*t-h*.045*arc,
                Scale=drop.size+(goal.Scale-drop.size)*t,Angle=start+delta*t,Flip=0
            };
            if (drop.side~=landing.side) then
                -- Switch between the two permitted sides while edge-on.
                if (t<.5) then landing.side=drop.side; end
                landing.pose.Yaw = math.pi*(t<.5 and t or t-1);
            end
            paint(landing);
        end
        motions = active;
        local pixels = bRead and renderer:readPixels(w,h);
        renderer:present();
        return pixels,hovered,moving,progress<1;
    end
    local function grip(card,sx,sy,source)
        if (source and source.getPurpose()=="Play") then
            local origin = origins[card] or origins[source];
            if (not origin or not source.containsCard(card)) then return; end
            return {hand=source,board=true,card=card,x=sx or origin.X,y=sy or origin.Y,
                size=origin.Scale,angle=origin.Angle,side=origin.Flip==0 and "front" or "back"};
        end
        local state = motions[card];
        if (state and state.animator.getPose().Flip==0) then
            local pose = state.animator.getPose();
            return {card=card,x=sx,y=sy,size=pose.Scale,side=state.side};
        end
    end
    return {render=render,previewMoves=previewMoves,grip=grip,boardPick=function(x,y) if (boardPick) then return boardPick(x,y); end end,origin=function(o) return origins[o]; end,info=function() return renderer:info(); end,pick=function(x,y) if (pick) then return pick(x,y); end end,upload=upload,close=function() renderer:close(); end};
end

return TableRenderer;
