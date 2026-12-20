-- SPDX-License-Identifier: GPL-3.0-only
-- Read-only public queries. Fixed hosts, TLS verification, no redirects or auth.
local M={}
local function shell(s) return "'"..s:gsub("'","'\\''").."'" end
function M.client(lfs)
    local bin
    for _,p in ipairs({'/usr/bin/curl','/bin/curl','/mnt/us/curl-armhf','/mnt/us/koreader/curl'}) do if lfs.attributes(p,'mode')=='file' then bin=p;break end end
    local until_at={};local last={}
    return function(url,body,kind)
        local host=url:match('^https://([%w%.%-]+)');local route=url:match('^https://[%w%.%-]+([^?#]*)')
        if not (url=='https://graphql.anilist.co' or (host=='www.animeclick.it' or host=='animeclick.it') and (route=='/ricerca/manga' or route=='/ricerca/manga/' or route=='/cerca' or route=='/cerca/') and not url:find('#',1,true)) then return nil,'endpoint pubblico non autorizzato' end
        if not bin then return nil,'curl TLS non disponibile' end
        if type(body)~='string' or #body>32768 then return nil,'richiesta non valida' end
        local now=os.time();if (until_at[host] or 0)>now then return nil,'pausa dopo HTTP 429/403' end
        if last[host] and now-last[host]<2 then return nil,'pausa prudenziale (2 secondi)' end
        last[host]=now
        local path=os.tmpname();os.remove(path);if not lfs.mkdir(path) then return nil,'cartella temporanea non disponibile' end
        os.execute('chmod 700 '..shell(path))
        local function cleanup() for _,f in ipairs({'request','response','status','headers'}) do os.remove(path..'/'..f) end;lfs.rmdir(path) end
        local ok,result,err=pcall(function()
            local req=assert(io.open(path..'/request','wb'));req:write(body);req:close()
            local ca='';for _,p in ipairs({'data/ca-bundle.crt','/mnt/us/koreader/data/ca-bundle.crt','/etc/ssl/certs/ca-certificates.crt'}) do if lfs.attributes(p,'mode')=='file' then ca=' --cacert '..shell(p);break end end
            local ct=kind=='json' and 'application/json' or 'application/x-www-form-urlencoded'
            local cmd=shell(bin)..' -q --silent --proto =https --connect-timeout 8 --max-time 15 --max-filesize 1048576'..ca..' -H '..shell('Content-Type: '..ct)..' --data-binary @'..shell(path..'/request')..' -D '..shell(path..'/headers')..' -o '..shell(path..'/response')..' -w '..shell('%{http_code}')..' '..shell(url)..' >'..shell(path..'/status')..' 2>/dev/null'
            local status=os.execute(cmd);if status~=0 and status~=true then return nil,'richiesta TLS non riuscita' end
            local sf=assert(io.open(path..'/status','rb'));local code=tonumber(sf:read('*a'));sf:close()
            if code==429 or code==403 then
                local retry=300;local hf=io.open(path..'/headers','rb');if hf then local h=hf:read(16384) or '';hf:close();retry=math.max(retry,tonumber(h:lower():match('retry%-after:%s*(%d+)')) or 0) end
                until_at[host]=os.time()+retry
            end
            if code~=200 then return nil,'HTTP '..tostring(code) end
            local rf=assert(io.open(path..'/response','rb'));local raw=rf:read(1048577);rf:close();if not raw or #raw>1048576 then return nil,'risposta troppo grande' end
            return raw
        end)
        cleanup();if not ok then return nil,'errore trasporto pubblico' end;return result,err
    end
end
return M
