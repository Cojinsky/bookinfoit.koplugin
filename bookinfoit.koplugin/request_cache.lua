-- SPDX-License-Identifier: GPL-3.0-only
-- Bounded, memory-only request reuse. Only discovery index pages are
-- shared across searches; issue/book detail pages always revalidate on refresh.
local M={}
local MAX_BYTES,MAX_ITEMS=3000000,12
local function newCache()
    return {items={},order={},bytes=0}
end
local function remove(cache,url)
    local e=cache.items[url]
    if not e then return end
    cache.bytes=cache.bytes-e.bytes
    cache.items[url]=nil
    for i,k in ipairs(cache.order) do if k==url then table.remove(cache.order,i);break end end
end
local function get(cache,url,now,ttl)
    local e=cache.items[url]
    if e and ttl and (now<e.at or now-e.at>=ttl) then remove(cache,url);return end
    return e
end
local function put(cache,url,body,err,now)
    local bytes=type(body)=="string" and #body or 0
    if bytes>MAX_BYTES then return end
    remove(cache,url)
    while #cache.order>=MAX_ITEMS or cache.bytes+bytes>MAX_BYTES do remove(cache,cache.order[1]) end
    cache.items[url]={body=body,err=err,at=now,bytes=bytes}
    cache.order[#cache.order+1]=url
    cache.bytes=cache.bytes+bytes
end
local function discoveryURL(url)
    return type(url)=="string" and (url:match("^https://www%.comicsbox%.it/serieitaliane%?l=[A-Z]$") or url:match("^https://www%.comicsbox%.it/serie/[%w_%-]+$"))
end
function M.discovery() return newCache() end
function M.wrap(raw,shared,force,clock)
    clock=clock or os.time
    local start=clock()
    local local_cache=newCache()
    local requests,hits=0,0
    local function fetch(url)
        if type(url)~="string" then return raw(url) end
        local now=clock()
        local e=get(local_cache,url,now)
        if e then hits=hits+1;return e.body,e.err end
        local index=shared and discoveryURL(url)
        if index and force then remove(shared,url) end
        if index and not force then
            e=get(shared,url,now,300)
            if e then hits=hits+1;return e.body,e.err end
        end
        requests=requests+1
        local body,err=raw(url)
        -- Cache successful bodies and stable not-found responses only within
        -- this search. Never cache HTTP limits, errors, or anti-bot pages.
        local valid=not err and type(body)=="string" and #body>0
            and not body:find("anomaly-modal",1,true)
            and not body:find("anomaly.js",1,true)
            and not body:find("cf-chl-",1,true)
            and not body:find("/cdn-cgi/challenge-platform",1,true)
            and not body:find("Connessione MySQL fallita",1,true)
        if valid or err=="HTTP 404" or err=="HTTP 410" then
            put(local_cache,url,body,err,now)
        end
        -- Store only index-like responses with at least one actual link.
        if index and valid and (body:match('/serie/[%w_%-]+') or body:match('/albo/[%w_%-]+')) then
            put(shared,url,body,err,now)
        end
        return body,err
    end
    local function stats() return {requests=requests,hits=hits,seconds=math.max(0,clock()-start)} end
    return fetch,stats
end
return M
