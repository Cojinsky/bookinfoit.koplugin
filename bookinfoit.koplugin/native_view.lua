-- SPDX-License-Identifier: GPL-3.0-only
-- Native KOReader widgets: no HTML, data URI or half-star font in main view.
local M={}
function M.new(file,r,buttons,ui,V,title)
    local Device=require('device');local screen=Device.screen
    local Font=require('ui/font');local TextViewer=require('ui/widget/textviewer')
    local Box=require('ui/widget/textboxwidget');local Image=require('ui/widget/imagewidget')
    local Vertical=require('ui/widget/verticalgroup');local Horizontal=require('ui/widget/horizontalgroup')
    local HSpan=require('ui/widget/horizontalspan');local VSpan=require('ui/widget/verticalspan')
    local Frame=require('ui/widget/container/framecontainer')
    local B=require('ffi/blitbuffer')
    local function scale(n) return screen:scaleBySize(n) end
    local function face(name,size) return Font:getFace(name,size) end
    local function text(s,w,name,size) return Box:new{text=s,width=w,face=face(name,size),alignment='left',justified=false} end
    local function header(width)
        local cover
        local ok,bb=pcall(function()
            local BIM=require('apps/filemanager/filemanagerbookinfo')
            return BIM:getCoverImage(ui and ui.document,file)
        end)
        if ok and bb then
            local w,h=bb:getWidth(),bb:getHeight();local k=math.min(scale(105)/w,scale(150)/h)
            if k>0 then cover=Image:new{image=bb,width=math.max(1,math.floor(w*k)),height=math.max(1,math.floor(h*k)),scale_factor=0} end
        end
        local w=width-scale(20)-(cover and cover:getSize().w+scale(9) or 0)
        local group=Vertical:new{align='left'}
        local titletext=r.display_title or r.title or 'Libro'
        group[1]=text(titletext,w,'smalltfont',22)
        if r.author and r.author~='' then
            local good,italic=pcall(text,r.author,w,'NotoSans-Italic.ttf',18)
            group[#group+1]=good and italic or text(r.author,w,'smallinfofont',18)
        end
        if r.rating then
            local star=V.star_buffer(r.rating)
            if star then
                local sw=math.min(scale(105),math.floor(w*0.49));local sh=math.floor(sw*30/155)
                group[#group+1]=Horizontal:new{align='center',Image:new{image=star,width=sw,height=sh},HSpan:new{width=scale(5)},text(V.decimal(r.rating)..'/5',w-sw-scale(5),'smalltfont',18)}
            else group[#group+1]=text(V.safeStars(r.rating)..' '..V.decimal(r.rating)..'/5',w,'smalltfont',18) end
            group[#group+1]=text((r.count and tostring(r.count)..' valutazioni' or '')..(r.rating_source and ' · '..r.rating_source or ''),w,'x_smallinfofont',15)
        else group[#group+1]=text('Voto verificato non disponibile',w,'x_smallinfofont',16) end
        local header_content=group
        if cover then header_content=Horizontal:new{align='top',cover,HSpan:new{width=scale(9)},group} end
        return Frame:new{padding=scale(8),margin=0,bordersize=0,background=B.COLOR_WHITE,header_content}
    end
    local Viewer=TextViewer:extend{}
    function Viewer:init(reinit)
        local w=self.width or screen:getWidth()-scale(30)
        local h=screen:getHeight()-scale(30)
        local top=header(w);local hh=top:getSize().h
        if hh>h*0.40 then top:free();error('header troppo alto') end
        self.height=h-hh;self.width=w
        TextViewer.init(self,reinit)
        local vg=self.frame and self.frame[1]
        assert(vg and vg.resetLayout,'layout TextViewer non compatibile')
        table.insert(vg,2,top);vg:resetLayout()
        -- The original frame has a smaller computed size; recompute enclosing geometry.
        if self.movable and self.movable.dimen then self.movable.dimen.h=self.frame:getSize().h end
    end
    local body={'TRAMA',V.plotText(r)}
    local index=V.anthologyIndex(r);if index then body[#body+1]=index end
    if r.description_source and r.description_source~='' then body[#body+1]='Fonte: '..r.description_source end
    if r.excerpt then body[#body+1]='ESTRATTO EDITORIALE (non trama verificata)\n'..r.excerpt end
    local editorial=V.editorial(r)
    local plot=body[1]..'\n'..table.concat(body,'\n\n',2)
    if editorial then plot=editorial..'\n\n'..plot end
    return Viewer:new{title=title,text=plot,buttons_table=buttons,alignment='left'}
end
return M
