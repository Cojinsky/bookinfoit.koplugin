-- SPDX-License-Identifier: GPL-3.0-only
local M={}
-- Cached anthology source URLs are pinned to the dedicated provider(s).
local catalog="https://www.collezionismofumetti.com/fumetti.php?idx=26055&l=P"
local function inducksURL(u,n)
    return type(u)=="string" and type(n)=="string" and n:match("^%d%d%d?$") and
        u=="https://inducks.org/issue.php?c=it%2FPM"..string.rep("+",5-#n)..n
end
function M.anthologyVerified(r)
    if type(r)~="table" or not r.anthology or type(r.display_title)~="string" or type(r.anthology_edition)~="table" then return false end
    local name,n=r.display_title:match("^(.-) # (%d+)$")
    if not n then return false end
    local num=tonumber(n)
    if name~="Paperino Mese" then
        local e=r.anthology_edition
        if e.series~=name or e.issue_number~=num then return false end
        local y,m
        if type(e.date)=="string" then y,m=e.date:match("^(%d%d%d%d)%-(%d%d)$") end
        if not y or tonumber(y)<1949 or tonumber(y)>2100 or tonumber(m)<1 or tonumber(m)>12 then return false end
        local u=r.anthology_identity_url
        if r.anthology_source=="Topolino (sito ufficiale)" then
            return name=="Topolino" and num>=3519 and num<=5000 and u=="https://www.topolino.it/topolino/"..num.."/"
        end
        local limits={["Topolino"]=999,["Zio Paperone"]=216,["I Grandi Classici Disney"]=99}
        return r.anthology_source=="Collezionismo Fumetti" and limits[name]~=nil and num>=1 and num<=limits[name]
            and tonumber(y)<=2010 and type(u)=="string" and u:match("^https://www%.collezionismofumetti%.com/fumetti%.php%?idx=%d+$")~=nil
    end
    if num<98 or num>170 then return false end
    local d=r.anthology_edition.date
    local y,m
    if type(d)=="string" then y,m=d:match("^(%d%d%d%d)%-(%d%d)$") end
    if not y or tonumber(y)<1988 or tonumber(y)>1994 or tonumber(m)<1 or tonumber(m)>12 then return false end
    local u=r.anthology_identity_url
    local exactNumber=r.anthology_edition.issue_number==tonumber(n)
    return (r.anthology_source=="Collezionismo Fumetti" and (u==catalog or (exactNumber and type(u)=="string" and u:match("^https://www%.collezionismofumetti%.com/fumetti%.php%?idx=%d+$"))))
        or (r.anthology_source=="INDUCKS" and inducksURL(u,n))
        or (r.anthology_source=="Archivio Losi Arnaldo" and exactNumber and u=="https://www.losiarnaldo.com/arnaldo/fumetti/Disney/Paperino/Paperino_Mese.php")
end
function M.plotText(r)
    if r.anthology then return "Albo antologico: nessuna trama complessiva verificata." end
    return r.description or "Trama verificabile non disponibile."
end
function M.anthologyIndexSource(r)
    if not M.anthologyVerified(r) or type(r.anthology_index)~="table" or #r.anthology_index==0 then return end
    local source=r.anthology_index_source or "INDUCKS"
    if source=="INDUCKS" and r.display_title:match("^Paperino Mese # %d+$") and inducksURL(r.anthology_index_url,r.display_title:match("(%d+)$")) then return source end
    if (source=="Collezionismo Fumetti" or source=="Topolino (sito ufficiale)") and source==r.anthology_source
        and r.anthology_index_url==r.anthology_identity_url and r.anthology_edition.issue_number~=nil then return source end
end
function M.anthologyIndex(r)
    if not r.anthology then return end
    local out={"INDICE DELLE STORIE"}
    local source=M.anthologyIndexSource(r)
    if source then
        local n=0
        for i,t in ipairs(r.anthology_index) do
            if type(t)=="string" and #t>0 and #t<=200 then
                n=n+1;out[#out+1]="• "..t
                local c=type(r.anthology_index_credits)=="table" and r.anthology_index_credits[i]
                if type(c)=="table" then
                    if type(c.writer)=="string" and #c.writer>0 and #c.writer<=300 then out[#out+1]="  Testi: "..c.writer end
                    if type(c.artist)=="string" and #c.artist>0 and #c.artist<=300 then out[#out+1]="  Disegni: "..c.artist end
                end
                if n>=80 then break end
            end
        end
        if n>0 then out[#out+1]="Fonte: "..source.." (titoli riconosciuti; indice potenzialmente parziale)";return table.concat(out,"\n") end
    end
    out[#out+1]="Indice non verificato o non disponibile."
    return table.concat(out,"\n")
end
function M.content(r)
    local idx=M.anthologyIndex(r)
    if idx then
        -- An anthology has no issue-level synopsis: prioritize useful index.
        return idx.."\n\nTRAMA\n"..M.plotText(r)
    end
    return "TRAMA\n"..M.plotText(r)
end
-- Display only bibliographic fields associated with a verified issue.
-- No inferred day, no automatic metadata writes.
function M.editorial(r)
    local u=r.comic_identity_url
    if M.anthologyVerified(r) then
        local e=r.anthology_edition
        local fields={}
        if type(e.publisher)=="string" and e.publisher~="" then fields[#fields+1]="EDITORE • "..e.publisher end
        fields[#fields+1]="DATA • "..e.date:sub(6,7).."/"..e.date:sub(1,4)
        if type(e.pages)=="number" and e.pages>0 and e.pages<=2000 then fields[#fields+1]="PAGINE • "..e.pages end
        fields[#fields+1]="FONTE • "..r.anthology_source
        return table.concat(fields,"\n")
    end
    if type(u)~="string" or not (u:match("^https://www%.comicsbox%.it/albo/[%w_%-]+/?$") or u:match("^https://comicsbox%.it/albo/[%w_%-]+/?$")) or type(r.comic_edition)~="table" then return end
    local e=r.comic_edition
    local fields={}
    if type(e.publisher)=="string" and e.publisher~="" then fields[#fields+1]="EDITORE • "..e.publisher end
    local y,m
    if type(e.date)=="string" then y,m=e.date:match("^(%d%d%d%d)%-(%d%d)$") end
    if y and m and tonumber(m)>=1 and tonumber(m)<=12 then fields[#fields+1]="DATA • "..m.."/"..y
    elseif type(e.date)=="string" and e.date:match("^%d%d%d%d$") then fields[#fields+1]="DATA • "..e.date end
    if #fields>0 then
        fields[#fields+1]="FONTE • ComicsBox"
        return table.concat(fields,"\n")
    end
end
function M.decimal(v) return string.format('%.1f',v):gsub('%.',',') end
function M.stars(v,icons)
    local f=icons and '\239\128\133' or '★'; local h=icons and '\239\132\163' or '⯪'; local e=icons and '\239\128\134' or '☆'
    local n=math.max(0,math.min(10,math.floor((tonumber(v) or 0)*2+0.5)))
    return string.rep(f,math.floor(n/2))..string.rep(h,n%2)..string.rep(e,5-math.ceil(n/2))
end
function M.safeStars(v) local n=math.max(0,math.min(5,math.floor((tonumber(v) or 0)+0.5)));return string.rep("★",n)..string.rep("☆",5-n) end
function M.escape(s) return (tostring(s or ''):gsub('&','&amp;'):gsub('<','&lt;'):gsub('>','&gt;'):gsub('"','&quot;')) end
local function data_png(bb)
    local p=os.tmpname(); local ok,out=pcall(function()
        assert(bb:writePNG(p)); local f=assert(io.open(p,'rb'));local raw=f:read(1048577); f:close();assert(#raw<=1048576);return 'data:image/png;base64,'..require('mime').b64(raw)
    end);os.remove(p);if ok then return out end
end
function M.cover(file)
    local ok,uri,w,h=pcall(function()
        local b=require('bookinfomanager'):getBookInfo(file,true)
        if not b or not b.cover_bb or b.ignore_cover then return end
        local bb=b.cover_bb;local w,h=bb:getWidth(),bb:getHeight();local ratio=math.min(1,180/w,250/h)
        local thumb=bb
        if ratio<1 then thumb=require('ui/renderimage'):scaleBlitBuffer(bb,math.max(1,math.floor(w*ratio)),math.max(1,math.floor(h*ratio)),false) end
        local uri=data_png(thumb); if thumb~=bb then thumb:free() end;bb:free()
        return uri,math.max(1,math.floor(w*ratio)),math.max(1,math.floor(h*ratio))
    end)
    if ok then return uri,w,h end
end
-- Exact fractional fill, independent of availability of a half-star font.
function M.star_buffer(rating)
    local ok,result=pcall(function()
        local B=require('ffi/blitbuffer');local bb=B.new(155,30,B.TYPE_BB8); bb:fill(B.COLOR_WHITE)
        local points={};for i=0,9 do local a=-math.pi/2+i*math.pi/5;local r=i%2==0 and 13 or 5.7;points[#points+1]={15+r*math.cos(a),15+r*math.sin(a)} end
        local function inside(x,y)
            local yes=false; local j=#points
            for i=1,#points do local a,b=points[i],points[j];if (a[2]>y)~=(b[2]>y) and x<(b[1]-a[1])*(y-a[2])/(b[2]-a[2])+a[1] then yes=not yes end;j=i end
            return yes
        end
        for k=0,4 do local part=math.min(1,math.max(0,rating-k));for y=0,29 do for x=0,29 do if inside(x+.5,y+.5) and ((part>=1 or (part>0 and x<2+26*part)) or not inside(x-1,y) or not inside(x+1,y) or not inside(x,y-1) or not inside(x,y+1)) then bb:setPixel(k*31+x,y,B.COLOR_BLACK) end end end end
        return bb
    end);if ok then return result end
end
function M.star_image(rating)
    local bb=M.star_buffer(rating);if not bb then return end
    local uri=data_png(bb);bb:free();return uri
end
function M.html(r,cover,w,h,stars)
    local esc=M.escape;local title=esc(r.display_title or r.title or 'Libro');local a=esc(r.author or '');local out={'<div style="font-family:sans-serif;line-height:1.15">'}
    if cover then out[#out+1]='<img src="'..cover..'" width="'..math.min(w or 100,110)..'" height="'..math.floor((h or 150)*math.min(w or 100,110)/(w or 100))..'" style="float:left;margin-right:12px;" />' end
    out[#out+1]='<h2 style="margin:0;font-size:1.3em">'..title..'</h2><p style="margin:0.15em 0"><i>'..(a~='' and a or 'Autore non verificato')..'</i></p>'
    if r.author_source then out[#out+1]='<p><small>'..esc(r.author_source)..'</small></p>' end
    if r.rating then
        local s=stars and ('<img src="'..stars..'" width="130" height="25" />') or esc(M.stars(r.rating))
        out[#out+1]='<p>'..s..' <b>'..M.decimal(r.rating)..'/5</b></p><p><small>'..esc(r.count or '')..' valutazioni · '..esc(r.rating_source)..'</small></p>'
    else out[#out+1]='<p>Voto verificato non disponibile.</p>' end
    out[#out+1]='<div style="clear:both"></div>'
    local editorial=M.editorial(r);if editorial then out[#out+1]='<p>'..esc(editorial):gsub('\n','<br/>')..'</p>' end
    out[#out+1]='<p>'..esc(M.content(r)):gsub('\n','<br/>')..'</p>'
    if r.description then out[#out+1]='<p><small>Fonte: '..esc(r.description_source)..'</small></p>' end
    if r.excerpt then out[#out+1]='<h3>Estratto editoriale (non trama verificata)</h3><p>'..esc(r.excerpt)..'</p>' end
    out[#out+1]='</div>';return table.concat(out)
end
return M
