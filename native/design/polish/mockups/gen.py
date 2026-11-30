import os
apps=[("Bank","#D6B889","M3 9.5 12 4l9 5.5M5 10v7M9.5 10v7M14.5 10v7M19 10v7M3.5 20h17"),
("Stats","#8FB3D9","M5 20V11M12 20V5M19 20v-6"),
("Insurance","#5E9BEA","M12 3l7 3v5.5c0 4.5-3 7.8-7 9.5-4-1.7-7-5-7-9.5V6zM9 12l2.2 2.2L15.5 10"),
("Market","#7AC8E0","M3 17l5-6 4 3 8-9M15 5h5v5"),
("Luxury","#E8B9A0","M6 4h12l3 5-9 11L3 9zM3 9h18M9 4l3 5 3-5"),
("Marketplace","#3DBDB4","M5 8h14l-1 12H6zM9 8V6a3 3 0 0 1 6 0v2"),
("Auctions","#E0935A","M13 4l5 5M10 7l5 5M6.5 10.5l5 5M4 20h9M9 13.5 4.5 18"),
("AirStay","#F0647A","M3 11l9-7 9 7M5.5 9.5V20h13V9.5M10 20v-5h4v5"),
("TechPro","#C6F04D","M7 7h10v10H7zM10 3v4M14 3v4M10 17v4M14 17v4M3 10h4M3 14h4M17 10h4M17 14h4"),
("Reviews","#B79CE6","M12 3.5l2.6 5.4 5.9.8-4.3 4.1 1 5.9L12 16.9l-5.2 2.8 1-5.9-4.3-4.1 5.9-.8z"),
("Rankings","#F2CF63","M8 4h8v5a4 4 0 0 1-8 0zM8 6H5v2a3 3 0 0 0 3 3M16 6h3v2a3 3 0 0 1-3 3M12 13v4M8.5 20h7"),
("World","#86A9DA","M3 12a9 9 0 1 0 18 0 9 9 0 0 0-18 0M3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18"),
("Inbox","#E0A878","M4 6h16v12H4zM4 7l8 6 8-6"),
("News","#EDE6D6","M5 5h11v14H7a2 2 0 0 1-2-2zM16 9h3v8a2 2 0 0 1-2 2M8 9h5M8 12h5M8 15h3"),
("Goals","#C98A6B","M3 12a9 9 0 1 0 18 0 9 9 0 0 0-18 0M7 12a5 5 0 1 0 10 0 5 5 0 0 0-10 0M11 12a1 1 0 1 0 2 0 1 1 0 0 0-2 0"),
("Settings","#A8A39A","M4 7h10M18 7h2M4 17h2M10 17h10M14 7a2 2 0 1 0 4 0 2 2 0 0 0-4 0M6 17a2 2 0 1 0 4 0 2 2 0 0 0-4 0")]
grid=""
for i,(n,c,d) in enumerate(apps):
    r,cc=divmod(i,4)
    badge='<em>9+</em>' if n=="Inbox" else ''
    grid+=f'<div class="app" style="--c:{c};left:{cc*89.5+11.75:.1f}px;top:{r*98}px"><div class="ic"><svg viewBox="0 0 24 24"><path d="{d}"/></svg>{badge}</div><span>{n}</span></div>\n'
tabs=[("Home","M4 11l8-7 8 7v9h-5v-6H9v6H4z",0),("Companies","M4 8h16v11H4zM9 8V6h6v2",0),("Phone","M8 3h8a1 1 0 0 1 1 1v16a1 1 0 0 1-1 1H8a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1zM11 18h2",1),("Store","M5 8h14l-1 12H6zM9 8V6a3 3 0 0 1 6 0v2",0)]
tabhtml="".join(f'<div class="tab{" on" if o else ""}"><svg viewBox="0 0 24 24"><path d="{d}"/></svg>{n}</div>' for n,d,o in tabs)
sb='''<div class="sb"><span class="sb-time">9:41</span><span class="sb-island"></span><span class="sb-right"><svg width="18" height="12" viewBox="0 0 18 12"><rect x="0" y="8" width="3" height="4" rx="1"/><rect x="5" y="5.5" width="3" height="6.5" rx="1"/><rect x="10" y="3" width="3" height="9" rx="1"/><rect x="15" y="0" width="3" height="12" rx="1"/></svg><svg width="17" height="12" viewBox="0 0 17 12"><path d="M8.5 2.3c2.5 0 4.8 1 6.5 2.6l1.1-1.2A11.2 11.2 0 0 0 8.5.6C5.6.6 2.9 1.8.9 3.7L2 4.9a9.4 9.4 0 0 1 6.5-2.6zm0 3.5c1.5 0 2.9.6 4 1.6l1.1-1.2a7.6 7.6 0 0 0-10.2 0l1.1 1.2c1.1-1 2.5-1.6 4-1.6zm0 3.4c-.8 0-1.5.3-2 .8l2 2.1 2-2.1c-.5-.5-1.2-.8-2-.8z"/></svg><svg width="27" height="13" viewBox="0 0 27 13"><rect x=".5" y=".5" width="23" height="12" rx="3.8" fill="none" stroke="#F8F5EE" stroke-opacity=".4"/><rect x="2" y="2" width="20" height="9" rx="2.5"/><path d="M25 4.5c.8.3 1.3 1 1.3 2s-.5 1.7-1.3 2z" fill-opacity=".45"/></svg></span></div>'''
rows=[("2 Feb","Café takings","+£1,840","£12,480",1),("1 Feb","Hughes Dairy","−£412","£10,640",0),("31 Jan","Loan repayment","−£950","£11,052",0),("30 Jan","Marketplace sale","+£620","£12,002",1)]
rh="".join(f'<div class="row"><span class="d">{d}</span><span class="n">{n}</span><b class="{"up" if u else "dn"}">{a}</b><span class="rb">{b}</span></div>' for d,n,a,b,u in rows)
html=open(os.path.join(os.path.dirname(__file__),"tpl.html")).read()
html=html.replace("%%GRID%%",grid).replace("%%TABS%%",tabhtml).replace("%%SB%%",sb).replace("%%ROWS%%",rh)
open(os.path.join(os.path.dirname(__file__),"phone-bank.html"),"w").write(html)
