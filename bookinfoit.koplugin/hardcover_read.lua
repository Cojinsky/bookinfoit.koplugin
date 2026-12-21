-- SPDX-License-Identifier: GPL-3.0-only
-- Use curl only with TLS validation; no HTTP fallback, no redirect, no token in argv/log.
local M={}
local function shell(s) return "'"..s:gsub("'","'\\''").."'" end
-- Only fixed, redacted diagnostic strings: no response contents or token.
function M.responseError(status,exit)
    local code,rc=tonumber(status),tonumber(exit)
    if not code or not rc then return "stato HTTPS non disponibile" end
    if code~=200 and code~=0 then
        local detail=({[401]="autenticazione non riuscita",[403]="accesso rifiutato",[429]="limite di richieste; riprovare più tardi",[503]="servizio non disponibile"})[code]
        return "HTTP "..status..(detail and (": "..detail) or "")
    end
    if rc==0 and code==200 then return nil end
    if rc==60 or rc==51 or rc==77 then return "verifica certificato TLS non riuscita (curl "..rc..")" end
    if rc==35 then return "connessione TLS non riuscita (curl 35)" end
    if rc==28 then return "tempo massimo della richiesta superato (curl 28)" end
    if rc==6 then return "risoluzione DNS non riuscita (curl 6)" end
    if rc==7 then return "connessione al server non riuscita (curl 7)" end
    if rc==63 then return "risposta troppo grande (curl 63)" end
    return "richiesta HTTPS non riuscita (curl "..rc..")"
end
function M.client(token,json,lfs)
    if type(token)~='string' then return nil end
    token=token:gsub('^%s+',''):gsub('%s+$',''):gsub('^[Bb]earer%s+','')
    if token=='' or not token:match('^[%w%._~%+/%-=]+$') then return nil end
    local bin
    for _,p in ipairs({'/usr/bin/curl','/bin/curl','/usr/local/bin/curl','/mnt/us/extensions/curl/bin/curl','/mnt/us/curl-armhf','/mnt/us/koreader/curl','./curl'}) do if lfs.attributes(p,'mode')=='file' then bin=p;break end end
    if not bin then return function() return nil,'curl con TLS non disponibile; API non contattata' end end
    return function(query,variables)
        local path=os.tmpname(); os.remove(path)
        if not lfs.mkdir(path) then return nil,'cartella temporanea non disponibile' end
        os.execute('chmod 700 '..shell(path))
        local function cleanup() os.remove(path..'/request');os.remove(path..'/auth');os.remove(path..'/response');lfs.rmdir(path) end
        local ok,data,err=pcall(function()
            local req=assert(io.open(path..'/request','wb'));req:write(json.encode{query=query,variables=next(variables) and variables or nil});req:close()
            local auth=assert(io.open(path..'/auth','wb'));auth:write('header = "Authorization: Bearer '..token..'"\n');auth:close()
            local ca=''; for _,p in ipairs({'data/ca-bundle.crt','/mnt/us/koreader/data/ca-bundle.crt','/etc/ssl/certs/ca-certificates.crt','/etc/ssl/cert.pem','/etc/pki/tls/certs/ca-bundle.crt'}) do if lfs.attributes(p,'mode')=='file' then ca=' --cacert '..shell(p);break end end
            local cmd=shell(bin)..' -q --silent --fail --proto =https --connect-timeout 8 --max-time 15 --max-filesize 1048576'..ca..' --config '..shell(path..'/auth')..' -H '..shell('Content-Type: application/json')..' --data-binary @'..shell(path..'/request')..' --output '..shell(path..'/response')..' -w '..shell("BIIT_HTTP:%{http_code}")..' https://api.hardcover.app/v1/graphql 2>/dev/null; rc=$?; printf " BIIT_EXIT:%s" "$rc"'
            local pipe=io.popen(cmd,'r')
            if not pipe then return nil,'HTTPS non disponibile' end
            local output=pipe:read(128);pipe:close()
            local status,rc
            if type(output)=='string' then status,rc=output:match("^BIIT_HTTP:(%d%d%d) BIIT_EXIT:(%d+)$") end
            local failure=M.responseError(status,rc)
            if failure then return nil,failure end
            local f=assert(io.open(path..'/response','rb'));local raw=f:read(1048577);f:close(); if not raw or #raw>1048576 then return nil,'risposta troppo grande' end
            local decoded=json.decode(raw);if type(decoded)=='table' and type(decoded.errors)=='table' then
                for _,e in ipairs(decoded.errors) do
                    local msg=type(e)=='table' and tostring(e.message or ''):lower() or ''
                    if msg:find('alternative_titles',1,true) and (msg:find('field',1,true) or msg:find('not found',1,true)) then return nil,'campo alternative_titles non disponibile' end
                end
            end
            if type(decoded)~='table' or decoded.errors or type(decoded.data)~='table' then return nil,'risposta GraphQL non valida o errore API' end
            return decoded.data
        end)
        cleanup();if not ok then return nil,'richiesta API non riuscita' end;return data,err
    end
end
return M
