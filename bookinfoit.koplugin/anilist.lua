-- SPDX-License-Identifier: GPL-3.0-only
-- Public AniList lookup, not a backup or data storage service. Results are transient.
local M={}
local function list(x) return type(x)=='table' and x or {} end
local function text(x) return type(x)=='string' and x or '' end
local function key(s,P) return P.key(text(s):gsub('×','x')) end
local function authorKey(s,P)
    s=text(s):gsub('ū','u'):gsub('ō','o'):gsub('Ū','U'):gsub('Ō','O')
    return key(s,P)
end
local function authorMatch(a,b,P)
    if authorKey(a,P)==authorKey(b,P) then return true end
    local x,y=a:match('^(%S+)%s+(%S+)$');return x and authorKey(y..' '..x,P)==authorKey(b,P) or false
end
M.query=[[query($q:String!){Page(page:1,perPage:12){media(search:$q,type:MANGA,isAdult:false){id format title{romaji english native} synonyms averageScore stats{scoreDistribution{score amount}} staff(perPage:25){edges{role node{name{full alternative}}}}}}}]]
function M.choose(data,title,author,P)
    local matches,seen={},{}
    for _,m in ipairs(list(data and data.Page and data.Page.media)) do
        if type(m)=='table' and tonumber(m.id) and not seen[m.id] and (m.format=='MANGA' or m.format=='ONE_SHOT') then
            local names,authors,seenname={}, {},{}
            for _,k in ipairs({'romaji','english','native'}) do local n=text(m.title and m.title[k]);if n~='' then names[#names+1]=n end end
            for _,n in ipairs(list(m.synonyms)) do if type(n)=='string' then names[#names+1]=n end end
            local exact=false;for _,n in ipairs(names) do if P.titleEqual(n,title) then exact=true end end
            local authorok=text(author)==''
            for _,e in ipairs(list(m.staff and m.staff.edges)) do
                local role=text(e.role):lower();local name=e.node and e.node.name;local n=text(name and name.full)
                if n~='' and (role=='story' or role=='art' or role=='story & art' or role=='original creator' or role=='original story') then
                    if not seenname[n] then authors[#authors+1]=n;seenname[n]=true end
                    if authorMatch(n,text(author),P) then authorok=true end
                    for _,a in ipairs(list(name.alternative)) do if type(a)=='string' and authorMatch(a,text(author),P) then authorok=true end end
                end
            end
            if exact and authorok and #authors>0 then
                local count=0;for _,d in ipairs(list(m.stats and m.stats.scoreDistribution)) do local n=tonumber(d.amount);if n and n>=0 and n%1==0 then count=count+n end end
                local score=tonumber(m.averageScore);local rating=score and score>0 and score<=100 and count>0 and score/20 or nil
                matches[#matches+1]={id=tonumber(m.id),aliases=names,authors=authors,rating=rating,count=rating and count or nil,source='AniList (serie, online)'};seen[m.id]=true
            end
        end
    end
    if #matches==1 then return matches[1] end
    return nil,#matches>1 and 'più serie compatibili; indicare autore' or 'nessuna corrispondenza esatta'
end
function M.lookup(title,author,post,json,P)
    local raw,err=post('https://graphql.anilist.co',json.encode{query=M.query,variables={q=(P.seriesQueries(title)[2] or title)}},'json')
    if not raw then return nil,err end
    local ok,data=pcall(json.decode,raw);if not ok or type(data)~='table' or data.errors or type(data.data)~='table' then return nil,'risposta GraphQL non valida' end
    return M.choose(data.data,title,author,P)
end
return M
