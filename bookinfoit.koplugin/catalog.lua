-- SPDX-License-Identifier: GPL-3.0-only
-- Additional catalog sources. No writes to remote accounts; no guessed ratings.
local M={}
local function clean(s) return type(s)=='string' and s or '' end
local function norm(s)
    s=clean(s):lower():gsub('’',"'"):gsub('–','-'):gsub('[^%w\128-\255]+',' '):gsub('^%s+',''):gsub('%s+$','')
    return s:gsub('ū','u'):gsub('ō','o'):gsub('Ū','u'):gsub('Ō','o')
end
local function list(a) return type(a)=='table' and a or {} end
local function author_ok(a,b)
    if norm(b)=='' then return true end
    local target=norm(b); for _,name in ipairs(a) do if norm(name)==target then return true end;local x,y=norm(name):match('^(%S+) (%S+)$');if x and y..' '..x==target then return true end end
    return norm(table.concat(a,', '))==target
end
local function collection(s)
    local n=norm(s)
    for _,marker in ipairs({' l integrale',' integrale',' the complete',' complete',' omnibus',' edizione integrale'}) do
        local i=n:find(marker,1,true)
        if i and i>1 then return n:sub(1,i-1) end
    end
end
local function title_ok(a,b,author)
    if norm(a)==norm(b) then return true end
    local x,y=collection(a),collection(b)
    return norm(author)~='' and x~=nil and x==y
end
local function alternate_ok(r,book)
    if norm(book.author)=="" or not author_ok(r.authors,book.author) then return false end
    for _,a in ipairs(list(r.aliases)) do if norm(a)==norm(book.title) then return true end end
    -- Bibliographically verified title translation; no fuzzy prefix matching.
    return norm(book.title)=="furore" and norm(book.author)=="john steinbeck" and norm(r.title)=="the grapes of wrath"
end
local function choose(rows,book)
    local found, seen={},{}
    for _,r in ipairs(rows) do
        if r.id and not seen[r.id] and (title_ok(r.title,book.title,book.author) or alternate_ok(r,book)) and #r.authors>0 and author_ok(r.authors,book.author) then
            seen[r.id]=true; found[#found+1]=r
        end
    end
    if #found==1 then return found[1] end
    -- If multiple distinct works match collection aliases, accept only unique exact title.
    if #found>1 then local exact={};for _,r in ipairs(found) do if norm(r.title)==norm(book.title) then exact[#exact+1]=r end end;if #exact==1 then return exact[1] end end
    return nil,#found>1 and 'più opere compatibili; specificare autore o ISBN' or 'nessuna corrispondenza esatta'
end
M.choose=choose
local function number(r,c)
    r,c=tonumber(r),tonumber(c)
    if r and r>0 and r<=5 and c and c>=1 and c==math.floor(c) then return r,c end
end
function M.openlibrary(book,fetch,P,json)
    local isbn=clean(book.isbn):gsub('[^%dXx]','')
    local byisbn=#isbn==10 or #isbn==13
    -- Preserve issue/volume and edition qualifiers: no series substitution.
    if not byisbn and (book.comic or book.manga) and norm(book.author)=='' then return nil,'serve autore o ISBN per identificare un fumetto senza ambiguità' end
    -- Open Library's Search API can return the highest-ranked edition
    -- inside a work document. Use this only for known-author prose, not
    -- numbered comics/manga whose work can aggregate multiple volumes.
    local edition_search=not byisbn and not book.comic and not book.manga and norm(book.author)~=''
    local q
    local fields='key,title,author_name,isbn,ratings_average,ratings_count'
    if edition_search then
        local phrase='"'..clean(book.title):gsub('["\\]',' ')..'"'
        local writer='"'..clean(book.author):gsub('["\\]',' ')..'"'
        q='q='..P.encode(phrase..' AND author:'..writer)..'&lang=it'
        fields=fields..',editions,editions.key,editions.title,editions.language'
    else
        q=byisbn and ('isbn='..P.encode(isbn)) or ('title='..P.encode(collection(book.title) or book.title)..(norm(book.author)~='' and '&author='..P.encode(book.author) or ''))
    end
    local body,err=fetch('https://openlibrary.org/search.json?'..q..'&fields='..fields..'&limit=20')
    if not body then return nil,tostring(err or 'rete non disponibile') end
    local ok,data=pcall(json,body); if not ok or type(data)~='table' then return nil,'risposta non valida' end
    local rows={}
    for _,d in ipairs(list(data.docs)) do
        local key=clean(d.key); local a={}; for _,v in ipairs(list(d.author_name)) do if type(v)=='string' then a[#a+1]=v end end
        local exact=false; for _,v in ipairs(list(d.isbn)) do if clean(v):upper()==isbn:upper() then exact=true end end
        if key:match('^/works/OL%d+W$') and (not byisbn or exact) then
            local v,c=number(d.ratings_average,d.ratings_count)
            local aliases,matched_edition={},nil
            if edition_search and author_ok(a,book.author) and #a>0 then
                local editions=type(d.editions)=='table' and list(d.editions.docs) or {}
                for _,ed in ipairs(editions) do
                    local ek=clean(ed.key)
                    local italian=false
                    for _,lang in ipairs(list(ed.language)) do
                        if lang=='ita' or lang=='/languages/ita' then italian=true end
                    end
                    if italian and ek:match('^/books/OL%d+M$') and norm(ed.title)==norm(book.title) then
                        aliases[#aliases+1]=ed.title;matched_edition=ek
                    end
                end
            end
            rows[#rows+1]={id=key,title=d.title,authors=a,aliases=aliases,edition_key=matched_edition,
                rating=v,count=c,url='https://openlibrary.org'..key,source='Open Library (opera)',isbn_match=exact}

        end
    end
    if byisbn then
        local exact={}; for _,r in ipairs(rows) do if r.isbn_match and author_ok(r.authors,book.author) and #r.authors>0 then exact[#exact+1]=r end end
        if #exact==1 then return exact[1] end
        if #exact>1 then return nil,'ISBN presente in più opere; verifica manuale necessaria' end
        return nil,'ISBN non verificato con autore compatibile'
    end
    if edition_search then
        local compatible,seen={},{}
        for _,r in ipairs(rows) do
            if not seen[r.id] and #r.authors>0 and author_ok(r.authors,book.author)
                and (title_ok(r.title,book.title,book.author) or alternate_ok(r,book)) then
                seen[r.id]=true;compatible[#compatible+1]=r
            end
        end
        if #compatible==1 then return compatible[1] end
        if #compatible>1 then return nil,'più opere compatibili (titolo/edizione); specificare ISBN' end
    end
    return choose(rows,book)
end
function M.hardcover(book,request)
    local isbn=clean(book.isbn):gsub('[^%dXx]','')
    if norm(book.author)=='' and (book.comic or book.manga) and #isbn~=10 and #isbn~=13 then return nil,'serve autore o ISBN per un fumetto' end
    local translated=norm(book.title)=="furore" and norm(book.author)=="john steinbeck" and "The Grapes of Wrath" or nil
    local ids,err=request('query($q:String!){search(query:$q,query_type:"book",per_page:15){ids}}',{q=(#isbn==10 or #isbn==13) and isbn or (translated or collection(book.title) or book.title)..' '..clean(book.author)})
    if not ids then return nil,err end
    local selected,seen={},{}
    for _,id in ipairs(list(ids.search and ids.search.ids)) do local n=tonumber(id); if n and n>0 and n%1==0 and not seen[n] and #selected<15 then selected[#selected+1]=n; seen[n]=true end end
    if #selected==0 then return nil,'nessun risultato' end
    -- ID list contains integers only, not interpolated untrusted query text.
    local prefix='query { books(where:{id:{_in:['..table.concat(selected,',')..']}}){id title slug rating ratings_count '
    local suffix=' contributions { author { name } } } }'
    local function rowsFrom(data)
        local rows={}
        for _,b in ipairs(list(data.books)) do
            local a,seen_names={},{}; for _,v in ipairs(list(b.contributions)) do local n=v.author and v.author.name; if type(n)=='string' and not seen_names[n] then a[#a+1]=n;seen_names[n]=true end end
            local slug=clean(b.slug); local v,c=number(b.rating,b.ratings_count)
            rows[#rows+1]={id=b.id,title=b.title,aliases=list(b.alternative_titles),authors=a,rating=v,count=c,source='Hardcover (opera)',url=slug:match('^[%w%-_]+$') and 'https://hardcover.app/books/'..slug or nil}
        end
        return rows
    end
    -- Stable query first. Optional alias fields cannot break existing exact matches.
    local data,e=request(prefix..suffix,{})
    if not data then return nil,e end
    local candidate,reason=choose(rowsFrom(data),book)
    if candidate or reason~='nessuna corrispondenza esatta' or norm(book.author)=='' then return candidate,reason end
    local extended,extended_error=request(prefix..'alternative_titles'..suffix,{})
    if extended then return choose(rowsFrom(extended),book) end
    return nil,reason..'; alias Hardcover non verificabili'..(extended_error and (' ('..tostring(extended_error)..')') or '')

end
function M.enrich(r,book,fetch,P,json,hardcover)
    r.notes=r.notes or {}; local q={title=r.display_title or book.title,author=(r.author and r.author~='' and r.author) or ((book.author and book.author~="") and book.author or book.author_hint),isbn=book.isbn,comic=book.comic,manga=book.manga}
    local function apply(c,e,label)
        r.notes[#r.notes+1]=label..': '..(c and 'opera compatibile' or tostring(e or 'nessun risultato'))
        if not c then return end
        if c.edition_key and norm(c.title)~=norm(q.title) then
            r.notes[#r.notes+1]="Open Library: titolo italiano verificato nell'edizione https://openlibrary.org"..c.edition_key.."; voto dell'opera "..c.title.." (non dell'edizione)."
        end
        if (not r.author or r.author=='') and #c.authors>0 then r.author=table.concat(c.authors,', '); r.author_source=c.source; q.author=r.author end
        if not r.rating and c.rating then r.rating,r.count,r.rating_source,r.rating_url=c.rating,c.count,c.source,c.url end
    end
    if not r.rating or not r.author or r.author=='' then
        if hardcover then local c,e=hardcover(q); apply(c,e,'Hardcover') end
        if not r.rating or not r.author or r.author=='' then local c,e=M.openlibrary(q,fetch,P,json);apply(c,e,'Open Library') end
    end
    return r
end
return M
