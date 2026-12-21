-- SPDX-License-Identifier: GPL-3.0-only
-- Synthetic fixtures only; run from bookinfoit.koplugin/.
local R=dofile("request_cache.lua")
local P=dofile("providers.lua")
local V=dofile("presentation.lua")
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function nojson() error("unexpected JSON") end
local now,calls=100,0
local index="https://www.comicsbox.it/serieitaliane?l=S"
local detail="https://www.comicsbox.it/albo/EXAMPLE_004"
local shared=R.discovery()
local function request(u)
    calls=calls+1
    if u==index then return '<a href="/serie/EXAMPLE">Example</a>' end
    return "<h1>Example</h1>"
end
local f,stats=R.wrap(request,shared,false,function()return now end)
assert(f(index));assert(f(index));assert(f(detail));eq(calls,2);eq(stats().hits,1)
local f2=R.wrap(request,shared,false,function()return now end)
assert(f2(index));assert(f2(detail));eq(calls,3)
local f3=R.wrap(request,shared,true,function()return now end)
assert(f3(index));eq(calls,4)
now=400
local f4=R.wrap(request,shared,false,function()return now end)
assert(f4(index));eq(calls,5)
print("PASS: bounded discovery reuse, detail revalidation, forced refresh and TTL")
local blocked_calls=0
local f5=R.wrap(function()blocked_calls=blocked_calls+1;return nil,"HTTP 429" end,shared,true)
assert(not f5(index));assert(not f5(index));eq(blocked_calls,2)
assert(not shared.items[index])
local f6=R.wrap(function()return '<a href="/serie/EXAMPLE">cf-chl-test</a>' end,shared)
assert(f6(index));assert(not shared.items[index])
local miss=0;local f7=R.wrap(function()miss=miss+1;return nil,"HTTP 404" end)
local _,e=f7(detail);eq(e,"HTTP 404");f7(detail);eq(miss,1)
print("PASS: no retained throttling or challenge pages; deterministic 404 reuse")
local title="Serie di esempio # 4 | Il titolo"
local synopsis="Una storia inventata per il test, con un personaggio che torna nella sua città e ritrova gli amici della sua infanzia."
local html='<h1>'..title..'</h1><p>Sergio Bonelli Editore Agosto 2026</p><p>Serie di esempio</p><p><a href="/autore/ada">Ada Rossi</a> (script)</p><p>'..synopsis..'</p><p>24 pagine</p>'
local requests={}
local r=P.lookup({title=title,author="Ada Rossi",comic=true,cached_comic_identity_url=detail,skip_ddg=true,skip_google=true,native_rating_search=true},function(u)
    requests[#requests+1]=u
    if u==detail then return html end
    return nil,"HTTP 404"
end,nojson)
eq(requests[1],detail);eq(r.comic_identity_url,detail);eq(r.description,synopsis)
assert(not table.concat(requests," "):find("serieitaliane",1,true))
local r2=P.lookup({title=title,author="Ada Rossi",comic=true,cached_comic_identity_url=detail,skip_ddg=true,skip_google=true,native_rating_search=true},function(u)
    if u==detail then return html:gsub("# 4","# 5") end
    return nil,"HTTP 404"
end,nojson)
eq(r2.comic_identity_url,nil);eq(r2.description,nil)
print("PASS: cached issue identity saves discovery, wrong issue rejected")
local ed=V.editorial(r);assert(ed and ed:find("08/2026",1,true));assert(ed:find("Sergio Bonelli Editore",1,true))
eq(V.editorial({comic_edition=r.comic_edition}),nil)
eq(V.editorial({comic_identity_url="https://example.org/albo/EXAMPLE_004",comic_edition=r.comic_edition}),nil)
local year=V.editorial({comic_identity_url=detail,comic_edition={date="1989"}})
assert(year:find("1989",1,true));assert(not year:find("/",1,true))
print("PASS: verified editorial display preserves month/year precision and no inferred day")
local n=0
local cap=R.discovery()
local cache=R.wrap(function()n=n+1;return '<a href="/serie/EXAMPLE">Example</a>'..string.rep("x",700000) end,cap)
for i=65,90 do cache("https://www.comicsbox.it/serieitaliane?l="..string.char(i)) end
assert(cap.bytes<=3000000 and #cap.order<=12);eq(n,26)
print("PASS: discovery memory and entry limits")
-- Simulate opening an identified issue with no votes or synopsis. Existing
-- partial non-comic entries retain their original online retry behaviour.
local displayed,searches=0,0
local UI={show=function()end}
for _,m in ipairs({"datastorage","luasettings","ui/event","docsettings","apps/filemanager/filemanagerbookinfo","logger"}) do package.loaded[m]={} end
for _,m in ipairs({"ui/widget/infomessage","ui/widget/inputdialog","ui/widget/textviewer","ui/widget/confirmbox"}) do package.loaded[m]={new=function(_,t)return t end} end
package.loaded["ui/uimanager"]=UI
package.loaded["ui/widget/container/widgetcontainer"]={extend=function(_,t)return t end}
package.loaded["libs/libkoreader-lfs"]={attributes=function()return "file" end}
package.loaded["ui/network/manager"]={isConnected=function()return true end}
local Plugin=dofile("./main.lua")
local file="/fictional/library/sample.cbz"
local entry={title=title,display_title=title,comic_identity_url=detail}
local instance=setmetatable({entries={[file]=entry},auto_attempted={},getCached=function()return entry end,
    show=function(_,f,data)eq(data,entry);displayed=displayed+1 end,
    search=function()searches=searches+1 end,manualQuery=function()end,book=function()return {title=title} end},
    {__index=Plugin})
instance:open(file);eq(displayed,1);eq(searches,0)
entry={title="Sample"}
instance:open(file);eq(searches,1)
print("PASS: verified incomplete comic opens immediately; other incomplete cache retains online retry")
local limited=0
local r3=P.lookup({title=title,author="Ada Rossi",comic=true,cached_comic_identity_url=detail,skip_ddg=true,skip_google=true,native_rating_search=true},function(u)
    if u:find("comicsbox.it",1,true) then limited=limited+1;return nil,"HTTP 202" end
    return nil,"HTTP 404"
end,nojson)
eq(limited,1);eq(r3.comic_identity_url,nil)
print("PASS: ComicsBox HTTP 202 suppresses additional issue and index requests")
-- Use a cached plot URL even when the previous rating came from another source.
local ploturl="https://www.qlibri.it/narrativa-italiana/romanzi/titolo-di-esempio/"
local novel="Titolo di esempio"
local direct={}
local structured='<title>Titolo di esempio - Ada Rossi</title><h1>Titolo di esempio</h1><script type="application/ld+json">fixture</script>'
local function jsonfixture()
    return {["@type"]="Book",name=novel,author={name="Ada Rossi"},description=synopsis,aggregateRating={ratingValue=4.5,ratingCount=8,bestRating=5}}
end
local book=P.lookup({title=novel,author="Ada Rossi",cached_description_url=ploturl,direct_search=true,skip_google=true},function(u)
    direct[#direct+1]=u
    if u==ploturl then return structured end
    error("unnecessary discovery "..u)
end,jsonfixture)
eq(#direct,1);eq(direct[1],ploturl);eq(book.rating,4.5);eq(book.description,synopsis)
print("PASS: verified cached Italian synopsis URL avoids search-engine discovery")
