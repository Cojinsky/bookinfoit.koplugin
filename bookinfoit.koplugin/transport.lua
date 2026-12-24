-- SPDX-License-Identifier: GPL-3.0-only
-- Bounded, certificate- and hostname-verified HTTPS.
-- Public distribution uses curl only: no LuaSec fallback with uncertain
-- hostname validation, no insecure flags, and no retry on HTTP errors.
local M={}
local function exists(p)
    local f=io.open(p,"rb")
    if f then f:close();return true end
end
local function quote(s) return "'"..s:gsub("'","'\\''").."'" end
local function ca_file()
    for _,p in ipairs({"data/ca-bundle.crt","/mnt/us/koreader/data/ca-bundle.crt",
        "/etc/ssl/certs/ca-certificates.crt","/etc/ssl/cert.pem","/etc/pki/tls/certs/ca-bundle.crt"}) do
        if exists(p) then return p end
    end
end
function M.new()
    local started=os.time()
    local ca=ca_file()
    local curl
    for _,p in ipairs({"/usr/bin/curl","/bin/curl","/usr/local/bin/curl",
        "/mnt/us/extensions/curl/bin/curl","/mnt/us/curl-armhf","/mnt/us/koreader/curl","./curl"}) do
        if exists(p) then curl=p;break end
    end
    local max_body=1800000
    return function(url)
        if type(url)~="string" or not url:match("^https://[%w%.%-]+/") or url:find("[%z\r\n]") then
            return nil,"URL non valida"
        end
        local remaining=45-(os.time()-started)
        if remaining<=0 then return nil,"tempo massimo della ricerca" end
        if not curl then return nil,"curl con verifica TLS non disponibile" end
        local cmd=quote(curl).." -q -sS --connect-timeout 5 --max-time "..math.min(9,remaining)
            .." --max-filesize "..max_body.." -L --max-redirs 2 --proto '=https' --proto-redir '=https'"
            .." -H 'Accept-Language: it-IT,it;q=0.9' -H 'User-Agent: BookInfoIT/1.4.2-beta.10 (KOReader)'"
            ..(ca and " --cacert "..quote(ca) or "")
            .." -w "..quote("\\nBIIT_HTTP:%{http_code}").." "..quote(url)
            .." 2>/dev/null; rc=$?; printf '\\nBIIT_EXIT:%s' \"$rc\""
        local p=io.popen(cmd,"r")
        if not p then return nil,"HTTPS non disponibile" end
        local data=p:read(max_body+128)
        p:close()
        if type(data)~="string" then return nil,"risposta HTTPS assente" end
        local body,status,exit=data:match("^(.*)\nBIIT_HTTP:(%d%d%d)\nBIIT_EXIT:(%d+)$")
        if not body or #body>max_body then return nil,"risposta HTTP non valida o troppo grande" end
        -- Preserve the actual server status for higher-level cooldowns.
        local code=tonumber(status)
        if code~=200 and code~=0 then return nil,"HTTP "..status end
        if tonumber(exit)~=0 or code~=200 or #body==0 then return nil,"richiesta HTTPS non riuscita" end
        return body
    end
end
return M
