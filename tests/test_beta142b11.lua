-- Synthetic HTML and plot. Run from bookinfoit.koplugin.
local P,I=dofile("providers.lua"),dofile("identity.lua")
local plot="Una voce nel deserto conduce la squadra alla ricerca di un antico mistero che sembra senza risposta."
local function check(file,heading,code,number,names)
 local t=I.normalize("/mnt/us/Libri/Fumetti/"..file..".cbz",file:gsub("_"," "),"",{},P)
 local s,n,e=P.comicIssue(t)
 assert(n==number and not e:find("RCS") and not e:find("A63"),t)
 local html="<h1>"..heading.."</h1>Sergio Bonelli Editore Luglio 2026 "
 if names then
  html=html..'<a href="/autore/a">'..table.concat(names,'</a> (script) / <a href="/autore/b">')..'</a> (script) / <a href="/autore/d">Disegno</a> (art) '..plot.." 94 pagine"
 else html=html:gsub("Sergio Bonelli Editore Luglio 2026","RCS Quotidiani Agosto 2022")..plot.." Database italiano di fumetti" end
 local url="https://www.comicsbox.it/albo/"..code.."_"..string.format("%03d",number)
 local r=P.lookup({title=t,author="",comic=true,native_rating_search=true},function(u)
  if u=="https://www.comicsbox.it/serie/"..code then return '<a href="/albo/'..code..'_001">1</a>' end
  if u==url then return html end
  return nil,"HTTP 202"
 end,function()error("json")end)
 assert(r.description==plot and r.comic_identity_url==url,t..table.concat(r.notes,"; "))
 if names then
  assert(r.author==table.concat(names,", "),t)
  local another=html.." Seconda storia <a href='/autore/z'>Altro Nome</a> (script) "..plot.." 8 pagine"
  assert(P.comicsPage(another,t,"",t).opening)
  assert(not P.comicsPage((another:gsub("94 pagine","")),t,"",t))
  assert(not P.comicsPage((html:gsub("94 pagine","")),t,"",t))
 end
 assert(not P.comicsPage(html,"Altra serie # 123 | Altro titolo","",t))
 print("PASS",t)
end
check("Martin Mystere 437 I cancelli del deserto [A63]","Martin Mystère # 437 | I cancelli del deserto","MARTMYST",437,{"Enrico Lotti","Alessandro Mainardi"})
check("Martin Mystere 438 Che fine ha fatto Sergej Orloff [A63]","Martin Mystère # 438 | Che fine ha fatto Sergej Orloff?","MARTMYST",438,{"Carlo Recagno"})
check("Dylan Dog 480 Giu' nel sottomondo [A63]","Dylan Dog # 480 | Giù nel Sottomondo","DYLANDOG",480,{"Autore Uno","Autore Due","Autore Tre"})
check("Il_mondo_di_Andy_Capp_001_Una_birra_è_per_sempre_RCS_2022_08_26","Il Mondo di Andy Capp # 1 | Una birra è per sempre","ANDYCAP",1)
check("Il_mondo_di_Andy_Capp_002_Tutto_per_una_pinta_RCS_2022_09_02_c2c","Il Mondo di Andy Capp # 2 | Tutto per una pinta","ANDYCAP",2)
for _,f in ipairs({"Serie 001 Titolo RCS 2022 02 29","Serie 001 Titolo RCS 2022 09 02 extra","Serie 2022 Titolo c2c"}) do assert(P.comicFilename(f)==f) end
local R=dofile("request_cache.lua")
for _,code in ipairs({"202","429"}) do
 local calls=0
 local get=R.wrap(function()calls=calls+1;return '<a href="/albo/TEST_001">1</a>',"HTTP "..code end,R.discovery())
 for i=1,2 do get("https://www.comicsbox.it/serie/TEST") end
 assert(calls==2)
end
local name="Serie 001 Titolo RCS 2022 09 02 c2c"
assert(I.normalize("/Libri/Fumetti/"..name..".cbz",name,"",{number="2"},P)==name)
