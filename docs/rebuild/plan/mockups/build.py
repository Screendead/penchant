#!/usr/bin/env python3
"""Writes the mock-ups in this folder. Standard library only: python3 build.py

Each page is self-contained (all CSS inline, no fonts or network). Edit here, not the HTML.
"""
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))

CSS = r"""
*{box-sizing:border-box;margin:0;padding:0}
html{-webkit-text-size-adjust:100%}
body{font-family:-apple-system,BlinkMacSystemFont,"Helvetica Neue",Arial,sans-serif;background:#E4E1DA;color:#1D1C1A;padding:28px 28px 48px}
body.dark{background:#0E0E11;color:#EDEAF2}
h1.pg{font:800 22px/1.2 "Avenir Next","Helvetica Neue",sans-serif;margin-bottom:6px}
p.pg{font-size:14px;line-height:1.45;max-width:880px;margin-bottom:22px;opacity:.82}
p.pg a{color:inherit}
.row{display:flex;gap:56px;align-items:flex-start;flex-wrap:nowrap}
.row.gut{gap:40px}
.col{flex:none}
.col.gut{padding-left:150px}
.cap{font-size:13px;line-height:1.4;width:390px;margin:26px 0 0;opacity:.82}
.cap b{opacity:1}

/* phone */
.phone{position:relative;width:390px;height:844px;margin:17px}
.bezel{position:absolute;inset:0;border-radius:40px;box-shadow:0 0 0 14px #17171A,0 0 0 17px #3B3B41,0 24px 50px 6px rgba(0,0,0,.28);pointer-events:none;z-index:50}
.island{position:absolute;top:11px;left:50%;width:112px;height:32px;margin-left:-56px;border-radius:20px;background:#000;z-index:60}
.screen{position:absolute;inset:0;background:var(--bg);color:var(--text);font-family:var(--f-text);clip-path:inset(0 0 0 -170px);display:flex;flex-direction:column}
.screen>*{position:relative;z-index:2}
.backdrop,.veil{position:absolute!important;inset:0;pointer-events:none}
.backdrop{z-index:0!important;overflow:hidden}
.veil{z-index:40!important}
.status{height:52px;flex:none;display:flex;justify-content:space-between;align-items:center;padding:6px 34px 0;font:600 16px/1 var(--f-text);letter-spacing:.2px}
.status .r{display:flex;gap:6px;align-items:center}
.batt{width:25px;height:12px;border:1.5px solid currentColor;border-radius:4px;position:relative;opacity:.9}
.batt:before{content:"";position:absolute;inset:1.5px;right:5px;background:currentColor;border-radius:1.5px}
.sig{display:flex;gap:2px;align-items:flex-end;height:11px}
.sig i{width:3px;background:currentColor;border-radius:1px}
.content{flex:1;min-height:0;overflow:hidden;padding:0 16px}
.home{height:5px;width:134px;border-radius:3px;background:var(--text);opacity:.85;margin:8px auto 8px}

/* themes */
.paper{--bg:#F6F4EF;--surface:#FFFFFF;--surface2:#EFECE5;--text:#1D1C1A;--muted:#635E56;--line:rgba(29,28,26,.10);--outline:rgba(29,28,26,.55);--accent:#1D1C1A;--on-accent:#F6F4EF;
 --d1:#FFB347;--d2:#FF7A59;--d3:#E8505B;--d4:#9B5DE5;--d5:#4D96FF;--i1:#8F5600;--i2:#B03E1C;--i3:#B42A37;--i4:#6A31B5;--i5:#1D5FC2;
 --spoke:rgba(29,28,26,.5);--clear:#E3EFE4;--clear-ink:#276B43;--danger:#B42A37;--hub:#F6F4EF;--hand:#1D1C1A;
 --f-text:-apple-system,BlinkMacSystemFont,"Helvetica Neue",Arial,sans-serif;--f-display:"Avenir Next","Helvetica Neue",Arial,sans-serif;--f-mono:"SF Mono",ui-monospace,Menlo,Consolas,monospace;
 --r-card:24px;--r-tile:18px;--r-pill:999px}
.terminal{--bg:#020704;--surface:#051009;--surface2:#0A1C11;--text:#3CFF70;--muted:#9AA39D;--line:rgba(51,255,102,.15);--outline:rgba(51,255,102,.6);--accent:#33FF66;--on-accent:#020704;
 --d1:#FFB347;--d2:#FF7A59;--d3:#E95963;--d4:#A973E9;--d5:#4D96FF;--i1:#FFB347;--i2:#FF7A59;--i3:#F0737C;--i4:#B48AF0;--i5:#5CA0FF;
 --spoke:rgba(51,255,102,.6);--clear:#072414;--clear-ink:#A6FFC0;--danger:#FF5F57;--hub:#020704;--hand:#33FF66;
 --f-text:"SF Mono",ui-monospace,Menlo,Consolas,monospace;--f-display:"SF Mono",ui-monospace,Menlo,Consolas,monospace;--f-mono:"SF Mono",ui-monospace,Menlo,Consolas,monospace;
 --r-card:0px;--r-tile:0px;--r-pill:0px}
.neon{--bg:#0B0614;--surface:#130B20;--surface2:#1D1230;--text:#F7EEFF;--muted:#B9A8D4;--line:rgba(247,238,255,.14);--outline:rgba(64,224,255,.8);--accent:#FF2BD6;--on-accent:#12051C;
 --d1:#FFB347;--d2:#FF7A59;--d3:#E95963;--d4:#A973E9;--d5:#4D96FF;--i1:#FFB347;--i2:#FF7A59;--i3:#F0737C;--i4:#B48AF0;--i5:#4D96FF;
 --spoke:rgba(247,238,255,.5);--clear:#0C2230;--clear-ink:#7FE9FF;--danger:#FF8A8F;--hub:#0B0614;--hand:#FF2BD6;
 --f-text:-apple-system,BlinkMacSystemFont,"Helvetica Neue",Arial,sans-serif;--f-display:"Avenir Next","Helvetica Neue",Arial,sans-serif;--f-mono:"SF Mono",ui-monospace,Menlo,Consolas,monospace;
 --r-card:24px;--r-tile:18px;--r-pill:999px}

/* header */
.hd{display:flex;align-items:center;gap:8px;height:48px;margin-bottom:8px}
.rb{width:40px;height:40px;border-radius:50%;border:1px solid var(--line);background:var(--surface);display:flex;align-items:center;justify-content:center;flex:none;color:var(--text)}
.rb.off{opacity:.3}
.rb svg{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.datep{flex:1;height:40px;border-radius:var(--r-pill);background:var(--surface);border:1px solid var(--line);display:flex;align-items:center;justify-content:center;gap:8px;font:700 17px/1 var(--f-display)}
.datep span{font:400 14px/1 var(--f-text);color:var(--muted)}
.datep i{font-style:normal;font-size:11px;color:var(--muted)}

/* panes, needs */
.pane{background:var(--surface);border:1px solid var(--line);border-radius:var(--r-card);box-shadow:0 2px 8px rgba(29,28,26,.07);position:relative}
.sec{display:flex;justify-content:space-between;align-items:baseline;font:700 13px/1 var(--f-text);letter-spacing:.3px;color:var(--muted);margin:2px 6px 8px}
.sec b{color:var(--text);font-weight:700}
.need{padding:12px 14px 13px;border-top:1px solid var(--line);display:grid;grid-template-columns:24px 1fr;column-gap:10px}
.need:first-child{border-top:0}
.need .mk{width:20px;height:20px;border-radius:50%;border:2px solid var(--outline);margin-top:1px}
.need h3{font:600 16px/21px var(--f-text)}
.need p{font:400 13px/18px var(--f-text);color:var(--muted);margin-top:1px}
.ans{grid-column:2;display:flex;flex-wrap:wrap;gap:8px;margin-top:9px;align-items:center}
.tier{font:700 13px/1 var(--f-text);letter-spacing:.6px;text-transform:uppercase;color:var(--muted);padding:9px 14px 0 48px;border-top:1px solid var(--line)}
.tier+.need{border-top:0;padding-top:7px}
.tier:first-child{border-top:0;padding-top:12px}
.chip{min-height:34px;padding:0 13px;border-radius:var(--r-pill);border:1px solid var(--outline);font:600 13px/1 var(--f-text);display:inline-flex;align-items:center;gap:6px;color:var(--text);background:transparent;white-space:nowrap}
.chip.fill{background:var(--accent);color:var(--on-accent);border-color:var(--accent)}
.chip.quiet{border-color:transparent;color:var(--muted);padding:0 6px;text-decoration:underline;text-underline-offset:3px}
.chip .bd{width:10px;height:10px;border-radius:50%}
.fld{min-height:36px;border-radius:12px;border:1px solid var(--outline);background:var(--bg);padding:0 12px;display:inline-flex;align-items:center;font:500 15px/1 var(--f-mono);gap:6px}
.fld small{font:400 13px/1 var(--f-text);color:var(--muted)}
.fld.wide{flex:1 1 100%;font:400 14px/1 var(--f-text);color:var(--muted)}
.stp{display:inline-flex;align-items:center;gap:0;border:1px solid var(--outline);border-radius:var(--r-pill);min-height:34px;font:600 13px/1 var(--f-text);overflow:hidden}
.stp em{font-style:normal;padding:0 4px 0 11px}
.stp b{font:500 15px/1 var(--f-mono);padding:0 6px;min-width:26px;text-align:center}
.stp u{text-decoration:none;width:30px;height:34px;display:flex;align-items:center;justify-content:center;font-size:17px;color:var(--muted)}
.quietline{padding:14px 16px;font:400 14px/20px var(--f-text);color:var(--muted)}
.quietline b{color:var(--text);font-weight:600}
.strip{margin:10px 0 0;padding:12px 14px 12px 16px;border-radius:var(--r-tile);background:var(--surface2);display:flex;justify-content:space-between;gap:10px;align-items:center;font:500 14px/19px var(--f-text)}
.strip i{font-style:normal;font-size:18px;color:var(--muted)}

/* dial, tiles */
.dialw{display:flex;justify-content:center;margin:6px 0 0}
.dial text{font-family:var(--f-display);fill:var(--muted);paint-order:stroke;stroke:var(--bg);stroke-width:3px;stroke-linejoin:round}
.dial .hubt,.dial .hubs{stroke:none}
.dial .hubt{font:500 22px var(--f-mono);fill:var(--text)}
.dial .hubs{font:500 13px var(--f-text);fill:var(--muted)}
.dayline{text-align:center;font:400 13px/18px var(--f-text);color:var(--muted);margin:-2px 0 8px}
.tiles{display:grid;grid-template-columns:1fr 1fr;gap:10px;margin-top:6px}
.tile{background:var(--surface);border:1px solid var(--line);border-radius:var(--r-tile);padding:11px 12px 11px 14px;display:grid;grid-template-columns:1fr auto;row-gap:4px;position:relative;box-shadow:0 2px 8px rgba(29,28,26,.06)}
.tile .nm{font:600 15px/20px var(--f-text);display:flex;align-items:center;gap:7px}
.tile .nm i{width:11px;height:11px;border-radius:50%;flex:none}
.tile .tot{font:500 22px/26px var(--f-mono)}
.tile .tot small{font:400 13px/1 var(--f-text);color:var(--muted);margin-left:5px}
.tile .p1{grid-row:1/3;grid-column:2;align-self:center;width:36px;height:36px;border-radius:50%;border:1.5px solid var(--outline);display:flex;align-items:center;justify-content:center;font:600 13px/1 var(--f-mono)}
.tile .sp{display:flex;gap:2px;align-items:flex-end;height:12px;margin-left:8px}
.tile .sp s{width:3px;border-radius:1px;background:currentColor;opacity:.55;text-decoration:none}
.k1{color:var(--i1)}.k2{color:var(--i2)}.k3{color:var(--i3)}
.b1{background:var(--d1)}.b2{background:var(--d2)}.b3{background:var(--d3)}
.paper .b1{box-shadow:inset 0 0 0 1.25px var(--i1)}.paper .b2{box-shadow:inset 0 0 0 1.25px var(--i2)}.paper .b3{box-shadow:inset 0 0 0 1.25px var(--i3)}
.dline{display:flex;justify-content:space-between;padding:12px 16px;margin-top:10px;font:500 14px/19px var(--f-text);background:var(--surface);border:1px solid var(--line);border-radius:var(--r-tile)}
.dline span{color:var(--muted);font-weight:400}
.addnote{text-align:center;font:600 14px/1 var(--f-text);text-decoration:underline;text-underline-offset:3px;margin:16px 0}

/* bar */
.bar{flex:none;background:var(--bg);border-top:1px solid var(--line);padding:10px 14px 0}
.cfrow{display:flex;gap:10px;align-items:center}
.cf{flex:1;height:48px;border-radius:var(--r-pill);background:var(--surface);border:1px solid var(--outline);display:flex;align-items:center;padding:0 8px 0 16px;gap:10px;font:400 15px/1 var(--f-text);color:var(--muted)}
.cf .mic{margin-left:auto;width:34px;height:34px;border-radius:50%;display:flex;align-items:center;justify-content:center;color:var(--text)}
.cf svg,.tab svg{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.9;stroke-linecap:round;stroke-linejoin:round}
.logb{width:54px;height:54px;border-radius:50%;background:var(--accent);color:var(--on-accent);display:flex;align-items:center;justify-content:center;flex:none;box-shadow:0 8px 18px -6px rgba(29,28,26,.6);font:300 34px/1 var(--f-text);position:relative}
.logb svg{width:24px;height:24px;stroke:currentColor;stroke-width:2.6;stroke-linecap:round;fill:none}
.tabs{display:flex;margin-top:6px}
.tab{flex:1;height:50px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:4px;font:600 12px/1 var(--f-text);color:var(--muted);position:relative}
.tab.on{color:var(--text)}
.tab.on:after{content:"";position:absolute;top:0;width:28px;height:3px;border-radius:2px;background:var(--text)}
.tab .dot{position:absolute;top:8px;margin-left:22px;width:7px;height:7px;border-radius:50%;background:var(--danger)}
.tabs.withlog{align-items:center}
.tabs.withlog .logb{margin:0 6px 0 4px}

/* ---------- Terminal ---------- */
.terminal .screen{text-shadow:0 0 7px rgba(51,255,102,.45)}
.terminal .status,.terminal .home{color:#7DFF9C}
.terminal .home{background:#33FF66}
.terminal .rb{border-radius:0;border:0;background:none;color:#33FF66}
.terminal .rb:before,.terminal .rb:after{content:"";position:absolute;width:6px;height:36px;border:1.5px solid #33FF66}
.terminal .rb{position:relative}
.terminal .rb:before{left:0;border-right:0}.terminal .rb:after{right:0;border-left:0}
.terminal .datep{border:1px solid rgba(51,255,102,.42);background:rgba(2,7,4,.85);font-weight:700;font-size:15px}
.terminal .datep span{font-size:13px}
.terminal .pane,.terminal .tile,.terminal .dline{border:1px solid rgba(51,255,102,.42);box-shadow:0 0 0 3px rgba(51,255,102,.05);
 background:linear-gradient(#33FF66,#33FF66) 0 0/7px 2px no-repeat,linear-gradient(#33FF66,#33FF66) 0 0/2px 7px no-repeat,linear-gradient(#33FF66,#33FF66) 100% 0/7px 2px no-repeat,linear-gradient(#33FF66,#33FF66) 100% 0/2px 7px no-repeat,linear-gradient(#33FF66,#33FF66) 0 100%/7px 2px no-repeat,linear-gradient(#33FF66,#33FF66) 0 100%/2px 7px no-repeat,linear-gradient(#33FF66,#33FF66) 100% 100%/7px 2px no-repeat,linear-gradient(#33FF66,#33FF66) 100% 100%/2px 7px no-repeat,rgba(4,16,9,.9)}
.terminal .sec{font:700 13px/1 var(--f-mono);color:#F2F5F3;text-transform:uppercase;letter-spacing:1px;justify-content:flex-start;gap:8px}
.terminal .sec:before,.terminal .sec:after{content:"==";color:#5C9CFF;font-weight:500}
.terminal .sec b{display:none}
.terminal .need .mk{border:0;border-radius:0;width:24px;font:700 13px/20px var(--f-mono);color:#33FF66}
.terminal .need .mk:before{content:"[ ]"}
.terminal .need h3{font:600 15px/21px var(--f-mono)}
.terminal .need p{font-size:13px}
.terminal .chip{border:0;text-transform:uppercase;font:600 13px/1 var(--f-mono);letter-spacing:.5px;padding:0 3px;background:rgba(2,7,4,.85)}
.terminal .chip:before{content:"[";margin-right:2px;color:#33FF66;font-weight:700}
.terminal .chip:after{content:"]";margin-left:2px;color:#33FF66;font-weight:700}
.terminal .chip.fill{background:#33FF66;color:#020704;text-shadow:none;padding:0 10px;box-shadow:0 0 12px rgba(51,255,102,.35)}
.terminal .chip.fill:before,.terminal .chip.fill:after{color:#020704}
.terminal .chip.fill:after{content:"\2588";margin-left:8px;font-size:11px}
.terminal .chip.quiet{color:var(--muted);text-decoration:none;border-bottom:1px dotted rgba(51,255,102,.55);min-height:28px;background:none}
.terminal .chip.quiet:before,.terminal .chip.quiet:after{content:""}
.terminal .strip{background:rgba(4,16,9,.9);border-top:3px double rgba(51,255,102,.6);border-left:1px solid rgba(51,255,102,.4);border-right:1px solid rgba(51,255,102,.4);font:500 13px/19px var(--f-mono)}
.terminal .strip i{color:#3FD8D8}
.terminal .dial .hubt{font-weight:600}
.terminal .tile .nm i{border-radius:0}
.terminal .tile .p1{border-radius:0;border:0;position:relative}
.terminal .tile .p1:before,.terminal .tile .p1:after{content:"";position:absolute;width:5px;height:30px;border:1.5px solid #33FF66}
.terminal .tile .p1:before{left:0;border-right:0}.terminal .tile .p1:after{right:0;border-left:0}
.terminal .dayline{font-size:13px}
.terminal .bar{background:rgba(2,7,4,.94);border-top:1px solid rgba(51,255,102,.55);box-shadow:inset 0 3px 0 rgba(51,255,102,.07)}
.terminal .cf{border-radius:0;border:1px solid rgba(51,255,102,.42);background:#020704;color:#3CFF70;font:500 14px/1 var(--f-mono)}
.terminal .cf .mic{color:#33FF66}
.terminal .logb{border-radius:0;background:repeating-linear-gradient(#33FF66 0 2px,rgba(51,255,102,.82) 2px 3px);color:#020704;box-shadow:0 0 0 3px rgba(51,255,102,.12),0 0 0 6px rgba(51,255,102,.07);text-shadow:none;width:50px;height:50px;margin:0 5px}
.terminal .logb:before,.terminal .logb:after{content:"";position:absolute;top:-5px;bottom:-5px;width:10px;border:2px solid #7DFF9C}
.terminal .logb:before{left:-5px;border-right:0}.terminal .logb:after{right:-5px;border-left:0}
.terminal .tabs{background:rgba(51,255,102,.13);margin:10px -14px 0;padding:0 14px;height:30px}
.terminal .tab{height:30px;flex:none;padding:0 12px;flex-direction:row;font:500 13px/1 var(--f-mono);color:#3CFF70;text-transform:lowercase}
.terminal .tab svg{display:none}
.terminal .tab.on{background:#33FF66;color:#020704;font-weight:700;text-shadow:none}
.terminal .tab.on:after{display:none}
.terminal .tab .dot{position:static;margin:0 0 0 6px;border-radius:0;background:#FF5F57}
.rain{position:absolute;top:0;font:400 13px/17px "SF Mono",Menlo,monospace;color:#1C9E44;width:14px;text-align:center;word-break:break-all;opacity:.5;text-shadow:0 0 6px rgba(51,255,102,.6)}
.rain b{color:#D9FFE4;font-weight:400}
.crt{background:repeating-linear-gradient(to bottom,rgba(0,0,0,0) 0,rgba(0,0,0,0) 1.75px,rgba(0,0,0,.17) 1.9px,rgba(0,0,0,.17) 3px),radial-gradient(ellipse at center,rgba(0,0,0,0) 55%,rgba(0,0,0,.18) 80%,rgba(0,0,0,.6) 100%),linear-gradient(135deg,rgba(255,255,255,.05),rgba(255,255,255,0) 40%)}
.crt:after{content:"";position:absolute;left:0;right:0;top:52%;height:152px;background:linear-gradient(to bottom,rgba(51,255,102,0),rgba(51,255,102,.025) 70%,rgba(217,255,228,.07) 93%,rgba(0,0,0,.08) 96%,rgba(0,0,0,0))}

/* ---------- Neon ---------- */
.neon .rb{border:2px solid #19E6FF;background:rgba(11,6,20,.85);box-shadow:0 0 10px rgba(25,230,255,.75),inset 0 0 6px rgba(25,230,255,.45)}
.neon .datep{background:rgba(11,6,20,.85);border:1px solid rgba(247,238,255,.16)}
.neon .pane,.neon .tile,.neon .dline{border:1.5px solid transparent;background:linear-gradient(rgba(16,9,28,.9),rgba(16,9,28,.9)) padding-box,linear-gradient(135deg,#FF2BD6,#19E6FF) border-box;box-shadow:0 0 12px rgba(255,43,214,.28),0 0 12px rgba(25,230,255,.18)}
.neon .need .mk{border-color:#19E6FF;box-shadow:0 0 6px rgba(25,230,255,.7)}
.neon .chip{border:2px solid #4FEBFF;background:rgba(11,6,20,.85);box-shadow:0 0 8px rgba(25,230,255,.6),inset 0 0 5px rgba(25,230,255,.3)}
.neon .chip.fill{border-color:#FF7FE6;background:linear-gradient(rgba(255,255,255,.2),rgba(255,255,255,0) 50%,rgba(18,0,32,.15)),#FF2BD6;color:#12051C;box-shadow:0 0 12px rgba(255,43,214,.85)}
.neon .chip.quiet{border-color:transparent;box-shadow:none;background:none}
.neon .strip{background:rgba(19,11,32,.92);border-top:2px solid #C06BFF;box-shadow:0 -3px 12px -2px rgba(255,43,214,.5)}
.neon .tile .p1{border:2px solid #4FEBFF;box-shadow:0 0 8px rgba(25,230,255,.6)}
.neon .tile .nm i,.neon .dial .bead{filter:drop-shadow(0 0 5px currentColor)}
.neon .bar{background:rgba(11,6,20,.9);border-top:1.2px solid #FF6BE2;box-shadow:0 -2px 12px rgba(255,43,214,.45)}
.neon .cf{border:2px solid #4FEBFF;background:rgba(11,6,20,.85);box-shadow:0 0 9px rgba(25,230,255,.6),inset 0 0 6px rgba(25,230,255,.25)}
.neon .logb{box-shadow:0 0 0 2.2px #FF7FE6,0 0 14px 3px rgba(255,43,214,.8),0 0 0 7px #0B0614,0 0 0 8.2px #19E6FF,0 0 14px 8px rgba(25,230,255,.45);margin:0 8px 0 6px;width:50px;height:50px}
.neon .tab.on{color:#fff;text-shadow:0 0 8px rgba(255,43,214,.9)}
.neon .tab.on:after{background:#FF2BD6;box-shadow:0 0 8px #FF2BD6}
.neon .tab{color:#B9A8D4}
.nveil{background:repeating-linear-gradient(to bottom,rgba(0,0,0,0) 0 2px,rgba(0,0,0,.07) 2px 3px),radial-gradient(ellipse at center,rgba(0,0,0,0) 55%,rgba(0,0,0,.35) 100%)}

/* ---------- coach ---------- */
.peek{flex:none;height:44px;opacity:.45;padding:0 16px;overflow:hidden}
.sheet{flex:1;min-height:0;background:var(--bg);border-radius:28px 28px 0 0;border:1px solid var(--line);box-shadow:0 -6px 24px rgba(29,28,26,.14);display:flex;flex-direction:column;margin-top:-4px}
.scrim{position:absolute!important;inset:0;background:rgba(29,28,26,.22);z-index:1!important}
.grab{width:36px;height:5px;border-radius:3px;background:var(--outline);opacity:.5;margin:8px auto 0}
.chd{display:flex;align-items:center;justify-content:space-between;padding:6px 16px 10px;border-bottom:1px solid var(--line);flex:none}
.chd h2{font:800 19px/1 var(--f-display)}
.chd a{font:600 15px/1 var(--f-text);text-decoration:underline;text-underline-offset:3px;min-height:34px;display:flex;align-items:center}
.thread{flex:1;min-height:0;display:flex;flex-direction:column;justify-content:flex-end;padding:0 16px 10px;gap:10px;clip-path:inset(0 0 0 -190px)}
.me{align-self:flex-end;max-width:290px;background:var(--accent);color:var(--on-accent);border-radius:20px 20px 6px 20px;padding:10px 14px;font:400 15px/21px var(--f-text);flex:none}
.blk{position:relative;flex:none}
.say{font:400 15px/21px var(--f-text);padding:0 2px}
.tag{position:absolute;right:calc(100% + 44px);top:4px;white-space:nowrap;font:600 12px/1.2 "SF Mono",Menlo,monospace;color:#5B5750;background:#F4F2EC;border:1px solid #CFCBC2;border-radius:6px;padding:4px 7px;text-shadow:none}
.tag:after{content:"";position:absolute;left:100%;top:50%;width:24px;border-top:1px solid #9A968D}
.card{background:var(--surface);border:1px solid var(--line);border-radius:20px;box-shadow:0 2px 8px rgba(29,28,26,.07);padding:12px 14px}
.card h4{font:600 15px/20px var(--f-text)}
.card .sub{font:400 13px/18px var(--f-text);color:var(--muted)}
.btns{display:flex;gap:8px;margin-top:10px;flex-wrap:wrap;align-items:center}
.btn{min-height:40px;padding:0 16px;border-radius:999px;font:600 14px/1 var(--f-text);display:inline-flex;align-items:center;justify-content:center;border:1px solid var(--outline);gap:6px}
.btn.fill{background:var(--accent);color:var(--on-accent);border-color:var(--accent)}
.btn.wide{width:100%;justify-content:space-between;border-radius:16px;min-height:46px;background:var(--surface)}
.rrow{display:grid;grid-template-columns:24px 1fr auto;gap:10px;align-items:center;padding:9px 0;border-top:1px solid var(--line)}
.rrow:first-of-type{border-top:0}
.tick{width:22px;height:22px;border-radius:7px;background:var(--accent);color:var(--on-accent);display:flex;align-items:center;justify-content:center}
.tick svg{width:13px;height:13px;stroke:currentColor;stroke-width:3;fill:none;stroke-linecap:round;stroke-linejoin:round}
.rrow .t{font:600 15px/20px var(--f-text)}
.rrow .s{font:400 13px/18px var(--f-text);color:var(--muted)}
.wasnow{display:grid;grid-template-columns:auto 1fr;column-gap:12px;row-gap:3px;margin-top:8px;font:400 14px/20px var(--f-text)}
.wasnow b{font:500 14px/20px var(--f-mono)}
.wasnow span{color:var(--muted)}
.glyph{width:24px;height:24px;border-radius:50%;background:var(--clear);color:var(--clear-ink);display:inline-flex;align-items:center;justify-content:center;flex:none}
.glyph svg{width:13px;height:13px;stroke:currentColor;stroke-width:3;fill:none;stroke-linecap:round;stroke-linejoin:round}
.hrow{display:flex;gap:10px;align-items:center}
.chips{display:flex;gap:8px;flex-wrap:wrap}
.foot{font:500 13px/18px var(--f-text);color:var(--muted);display:flex;gap:6px;align-items:center;padding:0 2px}
.foot i{width:7px;height:7px;border-radius:50%;background:var(--clear-ink);flex:none}
.foot.cl i{background:var(--i4);border-radius:2px;transform:rotate(45deg)}
.foot u{text-underline-offset:3px}
.readbox{font:400 13px/18px var(--f-text);color:var(--muted);background:var(--surface2);border-radius:12px;padding:9px 12px}
.stat{display:flex;align-items:baseline;gap:8px;flex-wrap:wrap}
.stat b{font:500 26px/30px var(--f-mono)}
.stat span{font:400 14px/20px var(--f-text)}
.charts text{font:500 10.5px var(--f-mono);fill:var(--muted)}
.comp{flex:none;border-top:1px solid var(--line);padding:8px 14px 0;background:var(--bg)}
.allow{font:400 13px/18px var(--f-text);color:var(--muted);padding:0 4px 8px}
.mp{display:grid;grid-template-columns:38px 1fr;column-gap:8px;padding:6px 0;border-top:1px solid var(--line);align-items:baseline}
.mp:first-of-type{border-top:0}
.mp b{font:700 13px/18px var(--f-text);color:var(--muted)}
.mp .t{font:600 14px/19px var(--f-text)}
.mp .s{font:400 13px/17px var(--f-text);color:var(--muted)}
.new{font:700 11px/1 var(--f-text);letter-spacing:.4px;color:var(--clear-ink);background:var(--clear);border-radius:5px;padding:2px 5px;margin-left:6px;vertical-align:1px}

/* consent */
.cs{padding:6px 20px 0;overflow:hidden;flex:1;min-height:0}
.cs h2{font:800 24px/29px var(--f-display);margin:8px 0 8px}
.cs p{font:400 14px/20px var(--f-text);color:var(--text)}
.cs .ar{display:grid;grid-template-columns:26px 1fr 16px;gap:10px;align-items:center;min-height:44px;border-top:1px solid var(--line)}
.cs .ar:first-of-type{margin-top:10px}
.cs .ar b{font:600 15px/19px var(--f-text)}
.cs .ar div span{font:400 13px/17px var(--f-text);color:var(--muted);display:block}
.cs .ar i{font-style:normal;color:var(--muted);font-size:16px}
.cs .never{background:var(--surface2);border-radius:14px;padding:10px 12px;margin-top:10px;font:400 13px/18px var(--f-text)}

/* fan */
.fanwrap{position:absolute!important;inset:0;z-index:30!important}
.fanwrap svg text{font-family:var(--f-text)}
.hint{position:absolute;left:24px;right:24px;top:236px;z-index:3;text-align:center;font:500 14px/20px var(--f-text);color:#F6F4EF;background:rgba(29,28,26,.88);border-radius:16px;padding:10px 12px}

/* history */
.nav{display:flex;align-items:center;justify-content:space-between;height:44px}
.nav a{font:600 15px/1 var(--f-text);min-height:34px;display:flex;align-items:center;gap:4px}
.h1{font:900 30px/36px var(--f-display);letter-spacing:-.4px;margin:0 2px 10px}
.pills{display:flex;gap:8px;margin-bottom:10px}
.seg{display:flex;background:var(--surface2);border-radius:999px;padding:3px;margin-bottom:10px}
.seg span{flex:1;text-align:center;font:600 13px/30px var(--f-text);border-radius:999px;color:var(--muted)}
.seg span.on{background:var(--surface);color:var(--text);box-shadow:0 1px 3px rgba(29,28,26,.15)}
.figs{display:grid;grid-template-columns:repeat(4,1fr);gap:0;margin-top:8px;border-top:1px solid var(--line);padding-top:10px}
.figs div{font:400 13px/17px var(--f-text);color:var(--muted)}
.figs b{display:block;font:500 19px/24px var(--f-mono);color:var(--text)}

/* index */
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(300px,1fr));gap:26px}
.thumb{background:#F6F4EF;border:1px solid #CFCBC2;border-radius:14px;overflow:hidden;color:#1D1C1A}
.thumb .fr{height:300px;overflow:hidden;position:relative;background:#E4E1DA;display:block}
.thumb iframe{width:1320px;height:1000px;border:0;transform:scale(.3);transform-origin:0 0;pointer-events:none}
.thumb.one iframe{width:660px;transform:scale(.3);margin-left:calc(50% - 99px)}
.thumb .tx{padding:12px 14px 14px}
.thumb h3{font:700 15px/20px -apple-system,"Helvetica Neue",sans-serif}
.thumb h3 a{color:inherit}
.thumb p{font:400 13px/18px -apple-system,"Helvetica Neue",sans-serif;margin-top:4px;color:#4A463F}
.thumb p.sec2{color:#635E56;margin-top:6px}
.thumb p.lean{color:#8F5600;margin-top:6px}
h2.grp{font:800 17px/1.2 "Avenir Next","Helvetica Neue",sans-serif;margin:30px 0 12px}
"""

ICON = {
    'today': '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/></svg>',
    'history': '<svg viewBox="0 0 24 24"><path d="M4 20V10M10 20V4M16 20v-7M21 20H3"/></svg>',
    'training': '<svg viewBox="0 0 24 24"><path d="M3 12h18M6 8v8M18 8v8M3.5 10v4M20.5 10v4"/></svg>',
    'food': '<svg viewBox="0 0 24 24"><path d="M4 12h16a8 8 0 0 1-16 0zM9 4v4M12 3v5M15 4v4"/></svg>',
    'coach': '<svg viewBox="0 0 24 24"><path d="M5 5h14a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-7l-5 4v-4H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z"/></svg>',
    'mic': '<svg viewBox="0 0 24 24"><rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21"/></svg>',
    'person': '<svg viewBox="0 0 24 24"><circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/></svg>',
    'left': '<svg viewBox="0 0 24 24"><path d="M15 5l-7 7 7 7"/></svg>',
    'right': '<svg viewBox="0 0 24 24"><path d="M9 5l7 7-7 7"/></svg>',
    'plus': '<svg viewBox="0 0 24 24"><path d="M12 4v16M4 12h16"/></svg>',
    'x': '<svg viewBox="0 0 24 24"><path d="M5 5l14 14M19 5L5 19"/></svg>',
    'check': '<svg viewBox="0 0 24 24"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>',
}
TABNAME = {'today': 'Today', 'history': 'History', 'training': 'Training', 'food': 'Food', 'coach': 'Coach'}
TERMTAB = {'today': 'today', 'history': 'history', 'training': 'train', 'food': 'food', 'coach': 'coach'}

_uid = [0]


def uid():
    _uid[0] += 1
    return 'u%d' % _uid[0]


def pol(r, hour):
    a = hour / 24.0 * 2 * math.pi
    return (r * math.sin(a), -r * math.cos(a))


def dial(theme, now, beads=(), rim=(), petals=(), entries=0, size=290):
    """The Day Dial: 320-unit geometry from tokens.json (rim 124, hub 44, track 100, hand to 140)."""
    u = uid()
    o = ['<svg class="dial" width="%d" height="%d" viewBox="-170 -170 340 340" role="img" aria-label="Day Dial">' % (size, size)]
    if theme == 'neon':
        o.append('<defs><linearGradient id="%s" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#19E6FF"/>'
                 '<stop offset=".5" stop-color="#7B4DFF"/><stop offset="1" stop-color="#FF2BD6"/></linearGradient>'
                 '<filter id="%sb" x="-20%%" y="-20%%" width="140%%" height="140%%"><feGaussianBlur stdDeviation="5"/></filter></defs>' % (u, u))
    face = {'paper': 'var(--surface)', 'terminal': 'rgba(4,16,9,.75)', 'neon': 'rgba(11,6,20,.72)'}[theme]
    o.append('<circle r="124" fill="%s" stroke="var(--line)" stroke-width="1"/>' % face)
    for h in range(24):
        big = h % 6 == 0
        mid = h % 3 == 0
        x1, y1 = pol(54, h)
        x2, y2 = pol(140 if big else (124 if mid else 116), h)
        o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="var(--spoke)" stroke-width="%s" opacity="%s"/>' % (
            x1, y1, x2, y2, 1.4 if big else 1, 1 if big else (.7 if mid else .45)))
    for h, lab in ((0, '00'), (6, '06'), (12, '12'), (18, '18')):
        x, y = pol(155, h)
        o.append('<text x="%.1f" y="%.1f" text-anchor="middle" font-size="12" font-weight="700" letter-spacing=".6">%s</text>' % (x, y + 4.5, lab))
    if theme == 'terminal':
        for rr in (0.36 * 124, 0.68 * 124):
            o.append('<circle r="%.1f" fill="none" stroke="#33FF66" stroke-opacity=".3" stroke-width="1.2" stroke-dasharray="1.2 5"/>' % rr)
        # the radar beam, held at two o'clock as under reduce motion, with its trailing wedge
        for k, op in ((0, .05), (1, .09), (2, .16)):
            a0 = 4 - 5.0 * (3 - k) / 3
            xa, ya = pol(124, a0)
            xb, yb = pol(124, 4)
            o.append('<path d="M0 0L%.1f %.1fA124 124 0 0 1 %.1f %.1fZ" fill="#33FF66" opacity="%s"/>' % (xa, ya, xb, yb, op))
        xb, yb = pol(124, 4)
        o.append('<line x1="0" y1="0" x2="%.1f" y2="%.1f" stroke="#33FF66" stroke-opacity=".25" stroke-width="5"/>' % (xb, yb))
        o.append('<line x1="0" y1="0" x2="%.1f" y2="%.1f" stroke="#D9FFE4" stroke-opacity=".9" stroke-width="1.4"/>' % (xb, yb))
    if theme == 'neon':
        o.append('<circle r="134" fill="none" stroke="url(#%s)" stroke-width="7" filter="url(#%sb)" opacity=".9"/>' % (u, u))
        o.append('<circle r="134" fill="none" stroke="#2C1F42" stroke-width="3.6"/>')
        o.append('<circle r="134" fill="none" stroke="url(#%s)" stroke-width="2.4"/>' % u)
        o.append('<circle r="134" fill="none" stroke="#fff" stroke-opacity=".7" stroke-width=".9"/>')
        for h in range(24):
            big = h % 6 == 0
            x1, y1 = pol(134 - (15 if big else 11), h)
            x2, y2 = pol(127, h)
            o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#19E6FF" stroke-opacity="%s" stroke-width="%s"/>' % (
                x1, y1, x2, y2, .75 if big else .32, 1.8 if big else 1.1))
        # the comet, held at the top
        xa, ya = pol(134, 22.6)
        o.append('<path d="M%.1f %.1fA134 134 0 0 1 0 -134" fill="none" stroke="#BFF6FF" stroke-width="3.4" stroke-linecap="round" opacity=".8"/>' % (xa, ya))
        o.append('<circle cx="0" cy="-134" r="9" fill="#fff" opacity=".35" filter="url(#%sb)"/><circle cx="0" cy="-134" r="3.4" fill="#fff"/>' % u)
    ink = 'var(--text)' if theme != 'terminal' else '#F2F5F3'
    for hour in petals:
        a = hour / 24.0 * 360
        o.append('<g transform="rotate(%.1f)"><path d="M0 -131c5 5 5 12 0 16c-5 -4 -5 -11 0 -16z" fill="var(--muted)"/></g>' % a)
    for hour, n, r, track in beads:
        x, y = pol(track, hour)
        if theme == 'paper':
            o.append('<circle class="bead" cx="%.1f" cy="%.1f" r="%s" fill="var(--d%d)" stroke="var(--i%d)" stroke-width="1.25"/>' % (x, y, r, n, n))
        else:
            o.append('<circle cx="%.1f" cy="%.1f" r="%s" fill="var(--d%d)" opacity=".25"/>' % (x, y, r + 5, n))
            o.append('<circle class="bead" cx="%.1f" cy="%.1f" r="%s" fill="var(--d%d)"/>' % (x, y, r, n))
    x1, y1 = pol(44, now)
    x2, y2 = pol(140, now)
    xt, yt = pol(124, now)
    o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="var(--hand)" stroke-width="2.2"/>' % (x1, y1, x2, y2))
    o.append('<circle cx="%.1f" cy="%.1f" r="3.8" fill="var(--bg)" stroke="var(--hand)" stroke-width="2"/>' % (xt, yt))
    late = []
    for hour, kind in rim:
        a = hour / 24.0 * 360
        if kind == 'session':
            late.append('<g transform="rotate(%.1f)"><rect x="-6" y="-135" width="12" height="22" rx="6" fill="%s" stroke="%s" stroke-width="2.6"/></g>' % (a, face if theme == 'paper' else 'var(--bg)', ink))
        else:
            x, y = pol(124, hour)
            late.append('<circle cx="%.1f" cy="%.1f" r="4.2" fill="%s"/>' % (x, y, ink))
    o.extend(late)
    o.append('<circle r="44" fill="var(--hub)" stroke="var(--line)"/>')
    hh = int(now)
    mm = int(round((now - hh) * 60))
    o.append('<text class="hubt" y="2" text-anchor="middle">%02d:%02d</text>' % (hh, mm))
    o.append('<text class="hubs" y="21" text-anchor="middle">%s</text>' % ('%d entries' % entries if entries != 1 else '1 entry'))
    o.append('</svg>')
    return ''.join(o)


def chip(label, cls=''):
    return '<span class="chip %s">%s</span>' % (cls, label)


def need(title, reason='', answers=''):
    return ('<div class="need"><span class="mk"></span><div><h3>%s</h3>%s</div><div class="ans">%s</div></div>'
            % (title, '<p>%s</p>' % reason if reason else '', answers))


def tile(n, name, total, unit, spark=None, plus=True):
    sp = ''
    if spark:
        sp = '<span class="sp k%d">%s</span>' % (n, ''.join('<s style="height:%dpx"></s>' % max(2, v) for v in spark))
    return ('<div class="tile"><div class="nm k%d"><i class="b%d"></i>%s%s</div>%s<div class="tot">%s<small>%s</small></div></div>'
            % (n, n, name, sp, '<span class="p1">+1</span>' if plus else '', total, unit))


def status(time):
    return ('<div class="status"><span>%s</span><span class="r"><span class="sig"><i style="height:4px"></i><i style="height:6px"></i>'
            '<i style="height:8px"></i><i style="height:11px"></i></span><span class="batt"></span></span></div>' % time)


def bar(theme, tabs, on='today', field=True, dot=False, coach_tab=False, logx=False):
    logsvg = ICON['x'] if logx else ICON['plus']
    log = '<span class="logb" aria-label="Log">%s</span>' % logsvg
    t = []
    for i, k in enumerate(tabs):
        label = ('%d:%s%s' % (i, TERMTAB[k], '*' if k == on else '')) if theme == 'terminal' else TABNAME[k]
        t.append('<span class="tab%s">%s%s%s</span>' % (' on' if k == on else '', ICON[k], label,
                                                         '<i class="dot"></i>' if (dot and k == 'today') else ''))
    if field:
        ph = '&gt; ask or tell your coach_' if theme == 'terminal' else 'Ask or tell your coach'
        top = '<div class="cfrow"><div class="cf">%s<span class="mic">%s</span></div>%s</div>' % (ph, ICON['mic'], log)
        return '<div class="bar">%s<div class="tabs">%s</div><div class="home"></div></div>' % (top, ''.join(t))
    return '<div class="bar" style="padding-top:4px"><div class="tabs withlog">%s%s</div><div class="home"></div></div>' % (''.join(t), log)


def backdrop(theme):
    if theme == 'terminal':
        cols = []
        glyphs = 'ｱ7ﾊ0ﾐ3ｳ9ﾋ5ｼ2ﾅ8ｶ4ﾓ6ｻ1ﾜDﾂZｵ'
        for i, (x, top, n) in enumerate(((6, 40, 9), (40, 380, 7), (118, -10, 5), (204, 560, 6), (298, 110, 6), (352, 300, 12), (372, 20, 8), (160, 250, 4))):
            s = ''.join(glyphs[(i * 5 + j * 3) % len(glyphs)] for j in range(n - 1))
            cols.append('<div class="rain" style="left:%dpx;top:%dpx">%s<b>%s</b></div>' % (x, top, s, glyphs[(i * 7) % len(glyphs)]))
        return '<div class="backdrop" style="background:radial-gradient(ellipse at 50% 35%,#06140B,#020704 70%)">' + ''.join(cols) + '</div>'
    if theme == 'neon':
        hy = 600
        u = uid()
        o = ['<div class="backdrop"><svg width="390" height="844" viewBox="0 0 390 844"><defs>'
             '<linearGradient id="%ss" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#040109"/><stop offset=".55" stop-color="#120729"/><stop offset="1" stop-color="#3B0C55"/></linearGradient>'
             '<linearGradient id="%sn" x1="0" y1="0" x2="0" y2="1"><stop offset=".05" stop-color="#FFE65C"/><stop offset=".5" stop-color="#FF9A3C"/><stop offset="1" stop-color="#FF2B8A"/></linearGradient>'
             '<linearGradient id="%sf" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2A0838"/><stop offset=".35" stop-color="#07020E"/><stop offset="1" stop-color="#07020E"/></linearGradient>'
             '<linearGradient id="%sh" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FF3FA4" stop-opacity="0"/><stop offset="1" stop-color="#FF3FA4" stop-opacity=".38"/></linearGradient>'
             '<radialGradient id="%sg"><stop offset=".42" stop-color="#FF9A3C" stop-opacity=".2"/><stop offset=".62" stop-color="#FF2B8A" stop-opacity=".09"/><stop offset="1" stop-color="#FF2B8A" stop-opacity="0"/></radialGradient>'
             '<mask id="%sm"><rect width="390" height="844" fill="#fff"/>' % (u, u, u, u, u, u)]
        r = 118
        cy = hy - 0.3 * r
        y = cy - 0.42 * r
        gap, stripe = 0.03 * r, 0.13 * r
        while y < hy:
            o.append('<rect x="0" y="%.1f" width="390" height="%.1f" fill="#000"/>' % (y, gap))
            y += gap + stripe
            gap *= 1.45
            stripe *= 0.86
        o.append('</mask></defs>')
        o.append('<rect width="390" height="%d" fill="url(#%ss)"/>' % (hy, u))
        for i in range(46):
            sx = (i * 97 + 31) % 390
            sy = (i * i * 13 + i * 41) % 470
            o.append('<circle cx="%d" cy="%d" r="%s" fill="#FFF2FF" opacity="%s"/>' % (sx, sy, .7 + (i % 3) * .3, .35 + (i % 4) * .15))
        o.append('<rect y="%d" width="390" height="186" fill="url(#%sh)"/>' % (hy - 186, u))
        o.append('<circle cx="195" cy="%.1f" r="%d" fill="url(#%sg)"/>' % (cy, int(2.1 * r), u))
        o.append('<circle cx="195" cy="%.1f" r="%d" fill="url(#%sn)" mask="url(#%sm)" opacity=".62"/>' % (cy, r, u, u))
        o.append('<path d="M0 %d L0 %d L40 %d L78 %d L120 %d L150 %d L195 %d L240 %d L282 %d L318 %d L356 %d L390 %d L390 %d Z" fill="#0C0520" stroke="#7B4DFF" stroke-opacity=".55" stroke-width="1.1"/>'
                 % (hy, hy - 30, hy - 48, hy - 22, hy - 44, hy - 14, hy - 4, hy - 12, hy - 40, hy - 20, hy - 50, hy - 26, hy))
        o.append('<path d="M0 %d L0 %d L52 %d L104 %d M286 %d L338 %d L390 %d L390 %d" fill="none" stroke="#19E6FF" stroke-opacity=".75" stroke-width="1.1"/>'
                 % (hy, hy - 14, hy - 28, hy, hy, hy - 26, hy - 10, hy))
        o.append('<rect y="%d" width="390" height="%d" fill="url(#%sf)"/>' % (hy, 844 - hy, u))
        fh = 844 - hy
        for k in range(-9, 10):
            xb = 195 + k * 86
            o.append('<line x1="195" y1="%d" x2="%d" y2="844" stroke="#FF2BD6" stroke-opacity=".5" stroke-width="1.2"/>' % (hy, xb))
        for k in range(0, 9):
            d = 0.62 + k * 0.42
            yy = hy + fh * 0.62 / d
            near = 1 - k / 9.0
            o.append('<line x1="0" y1="%.1f" x2="390" y2="%.1f" stroke="#FF2BD6" stroke-opacity="%.2f" stroke-width="%.1f"/>' % (yy, yy, .25 + .6 * near, .6 + 1.1 * near))
        o.append('<rect y="%d" width="390" height="16" fill="#FF3FA4" opacity=".28"/><line x1="0" y1="%d" x2="390" y2="%d" stroke="#FFB0E6" stroke-width="1"/>' % (hy - 8, hy, hy))
        o.append('</svg></div>')
        return ''.join(o)
    return ''


def veil(theme):
    return {'terminal': '<div class="veil crt"></div>', 'neon': '<div class="veil nveil"></div>'}.get(theme, '')


def phone(theme, inner, label=''):
    return ('<div class="phone %s"%s><div class="screen">%s%s%s</div><div class="island"></div><div class="bezel"></div></div>'
            % (theme, ' aria-label="%s"' % label if label else '', backdrop(theme), inner, veil(theme)))


def header(date, sub, fwd=False):
    return ('<div class="hd"><span class="rb" aria-label="Settings">%s</span><span class="rb">%s</span>'
            '<span class="datep">%s <span>%s</span><i>&#9662;</i></span><span class="rb%s">%s</span></div>'
            % (ICON['person'], ICON['left'], date, sub, '' if fwd else ' off', ICON['right']))


def needs_pane(rows, count):
    head = '<div class="sec">Needs you<b>%s</b></div>' % count
    return head + '<div class="pane">' + ''.join(rows) + '</div>'


def today(theme, time, date, sub, needs, count, strip, dial_svg, dayline, tiles, tabs, extra='', scroll=0, field=True, on='today', dot=False):
    s = ''
    if strip:
        s = '<div class="strip"><span>%s</span><i>&rsaquo;</i></div>' % strip
    body = (header(date, sub) + needs_pane(needs, count) if needs is not None else header(date, sub)) + s
    body += '<div class="dialw">%s</div>' % dial_svg
    body += '<div class="dayline">%s</div>' % dayline if dayline else ''
    body += '<div class="tiles">%s</div>' % ''.join(tiles) + extra
    return (status(time) + '<div class="content"><div style="margin-top:%dpx">%s</div></div>' % (-scroll, body)
            + bar(theme, tabs, on=on, field=field, dot=dot))


def page(fname, title, lede, cols, dark=False, width=None):
    body = '<h1 class="pg">%s</h1><p class="pg">%s <a href="index.html">All screens</a></p><div class="row">%s</div>' % (
        title, lede, ''.join('<div class="col%s">%s<p class="cap">%s</p></div>' % (' gut' if g else '', p, c) for p, c, g in cols))
    write(fname, title, body, dark)


def write(fname, title, body, dark=False):
    html = ('<!doctype html>\n<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
            '<title>%s</title><style>%s</style></head><body%s>%s</body></html>\n' % (title, CSS, ' class="dark"' if dark else '', body))
    with open(os.path.join(HERE, fname), 'w') as f:
        f.write(html)


# ---------------------------------------------------------------- Today fixtures

def habit_chip(n, label):
    return '<span class="chip"><i class="bd b%d"></i>%s</span>' % (n, label)


def day1(theme='paper'):
    needs = [need('Log your first one.', '', habit_chip(1, '+1 Coffee') + habit_chip(2, '+1 Wine') + chip('Something else', 'quiet'))]
    return today(theme, '07:00', 'Today', 'Tue 1 Dec', needs, '1', None,
                 dial(theme, 7.0, entries=0, size=280), 'A clear day so far',
                 [tile(1, 'Coffee', '0', 'cups'), tile(2, 'Wine', '0', 'glasses')],
                 ['today', 'history'], extra='<div class="addnote">Add a note about this day</div>')


def day10(theme='paper', time=7.0, scroll=0, field=True, tabs=None, **kw):
    needs = [
        need('How do you feel this morning?', 'After yesterday&rsquo;s run-walk.',
             chip('Fine') + chip('A bit sore') + chip('Very sore') + chip('Something hurts')),
        need('Today: run-walk, 25 min, 18:00', '', chip('Start', 'fill') + chip('Mark done') + chip('Not today', 'quiet')),
        need('Save your recovery key.', 'It is the only way back in if you lose this phone.', chip('Save it') + chip('Later', 'quiet')),
    ]
    return today(theme, '07:00', 'Today', 'Thu 10 Dec', needs, '3', 'Last night: sleeping heart rate 4 above your usual.',
                 dial(theme, time, rim=[(18, 'session')], entries=0, size=262), '',
                 [tile(1, 'Coffee', '0', 'cups', [6, 9, 6, 12, 9, 6, 2]), tile(2, 'Wine', '0', 'glasses', [2, 2, 6, 2, 9, 12, 2]),
                  tile(3, 'Vape', '0', 'times', [9, 12, 9, 6, 9, 12, 2])],
                 tabs or ['today', 'history', 'training'], scroll=scroll, field=field, dot=True, **kw)


def day10_afternoon(theme='paper', field=True, tabs=None, quiet=True):
    """Day 10 at 15:30 with the morning's rows answered: the screen under the fan and the coach."""
    beads = [(7.6, 1, 8, 100), (9.2, 1, 8, 100), (9.5, 3, 6, 116), (11.2, 3, 6, 100), (13.1, 1, 8, 100), (14.4, 3, 6, 100)]
    q = ('<div class="sec">Needs you</div><div class="pane"><div class="quietline"><b>Nothing needed.</b> '
         'A check-in will come before 21:00. Session at 18:00.</div></div>')
    body = header('Today', 'Thu 10 Dec') + q
    body += '<div class="strip"><span>Caffeine: about a third of today&rsquo;s still in you at 23:00.</span><i>&rsaquo;</i></div>'
    body += '<div class="dialw">%s</div>' % dial(theme, 15.5, beads=beads, rim=[(18, 'session'), (8, 'meal'), (12.8, 'meal')], petals=[10.4], entries=6, size=300)
    body += '<div class="dayline">1 mood counted &middot; 2 meals</div>'
    body += '<div class="tiles">%s</div>' % ''.join([tile(1, 'Coffee', '3', 'cups', [6, 9, 6, 12, 9, 6, 9]), tile(2, 'Wine', '0', 'glasses', [2, 2, 6, 2, 9, 12, 2]),
                                                  tile(3, 'Vape', '3', 'times', [9, 12, 9, 6, 9, 12, 6])])
    return (status('15:30') + '<div class="content">%s</div>' % body
            + bar(theme, tabs or ['today', 'history', 'training'], field=field))


def day100(theme='paper', scroll=0):
    st = lambda nm, v: '<span class="stp"><em>%s</em><u>&minus;</u><b>%s</b><u>+</u></span>' % (nm, v)
    needs = [
        '<div class="tier">Today</div>',
        need('Today: lower body, 40 min, 07:30', '', chip('Start', 'fill') + chip('Mark done') + chip('Not today', 'quiet')),
        need('Weigh-in', 'Last week&rsquo;s figure is filled in.', '<span class="fld">81.4 <small>kg</small></span>' + chip('Save') + chip('Skip this week', 'quiet')),
        '<div class="tier">Catch up</div>',
        need('Anything different about yesterday?', '', '<span class="fld wide">A line about Sunday&hellip;</span>' + chip('Nothing different')),
        need('Your week is ready', '', chip('Open')),
        need('Guess this week', '', st('Coffee', '16') + st('Wine', '9') + st('Vape', '30') + chip('Skip', 'quiet')),
    ]
    extra = '<div class="addnote">Add a note about this day</div>'
    return today(theme, '07:00', 'Today', 'Mon 8 Mar', needs, '5', 'Wine: 1.8 a day this month, up from 1.4.',
                 dial(theme, 7.0, rim=[(7.5, 'session')], entries=0, size=280), 'A clear day so far',
                 [tile(1, 'Coffee', '0', 'cups', [6, 9, 6, 12, 9, 6, 2]), tile(2, 'Wine', '0', 'glasses', [6, 2, 6, 9, 9, 12, 12]),
                  tile(3, 'Vape', '0', 'times', [9, 12, 9, 6, 9, 12, 9])],
                 ['today', 'history', 'training', 'food'], extra=extra, scroll=scroll, dot=False)


# ---------------------------------------------------------------- coach

def blk(kind, inner, cls=''):
    return '<div class="blk %s"><span class="tag">%s</span>%s</div>' % (cls, kind, inner)


def foot_phone():
    return '<div class="foot"><i></i>On this phone</div>'


def foot_claude(read, detail=''):
    d = '<div class="readbox" style="margin-top:6px">%s</div>' % detail if detail else ''
    return '<div><div class="foot cl"><i></i>Claude &middot; read: <u>%s</u></div>%s</div>' % (read, d)


def composer(note='', placeholder='Ask or tell your coach'):
    n = '<div class="allow">%s</div>' % note if note else ''
    return ('<div class="comp">%s<div class="cfrow"><div class="cf">%s<span class="mic">%s</span></div>'
            '<span class="logb">%s</span></div><div class="home"></div></div>' % (n, placeholder, ICON['mic'], ICON['plus']))


def coach_sheet(time, thread, note='', peek_title='Today', top=False, date='Thu 10 Dec'):
    """The conversation raised over the current place (the coach-field option)."""
    peek = '<div class="peek"><div class="hd"><span class="rb">%s</span><span class="datep">%s <span>%s</span></span></div></div>' % (ICON['person'], peek_title, date)
    return (status(time) + '<div class="scrim"></div>' + peek + '<div class="sheet"><div class="grab"></div>'
            '<div class="chd"><h2>Coach</h2><a>Done</a></div><div class="thread"%s>%s</div>%s</div>' % (' style="justify-content:flex-start;padding-top:12px"' if top else '', thread, composer(note)))


def tickrow(title, sub, right):
    return '<div class="rrow"><span class="tick">%s</span><div><div class="t">%s</div><div class="s">%s</div></div>%s</div>' % (ICON['check'], title, sub, right)


def stepper(v):
    return '<span class="stp"><u>&minus;</u><b>%s</b><u>+</u></span>' % v


def receipt_two():
    return blk('receipt', '<div class="card"><div class="hrow"><span class="glyph">%s</span><h4>Logged 2 coffees and a mood</h4></div>'
               '<div class="wasnow"><span class="k1" style="font-weight:600">Coffee today</span><div><b>1</b> &rarr; <b>3</b> cups, at 09:10</div>'
               '<span>Mood</span><div><b>7</b> of 10, right now</div></div>'
               '<div class="btns"><span class="btn">Undo</span><span class="btn">Change</span></div></div>' % ICON['check'])


def two_coffees_review():
    t = '<div class="me">had two coffees and a 7 for mood</div>'
    t += blk('text', '<div class="say">Two things. Check them, then save.</div>')
    t += blk('review', '<div class="card">'
             + tickrow('<span class="k1">Coffee</span> &middot; 2 cups', 'Today, 09:10 &middot; one entry', stepper('2'))
             + tickrow('Mood &middot; 7 of 10', 'Right now &middot; add a word if you like', stepper('7'))
             + '<div class="chips" style="margin:2px 0 4px 34px">' + chip('Content') + chip('Calm') + chip('Hopeful') + chip('Other&hellip;', 'quiet') + '</div>'
             + '<div class="btns"><span class="btn fill">Save ticked</span><span class="btn">Change</span></div></div>')
    t += foot_phone()
    return t


def two_coffees_done():
    t = '<div class="me">had two coffees and a 7 for mood</div>'
    t += blk('text', '<div class="say">Logged 2 coffees and your mood.</div>')
    t += receipt_two()
    t += blk('replies', '<div class="chips">' + chip('What was going on?') + chip('Log something else') + '</div>')
    t += foot_phone()
    return t


def wine_chart(w=326, h=118):
    days = [1, 2, 0, 2, 3, 3, 1, 1, 2, 2, 2, 3, 4, 1, 0, 2, 2]
    o = ['<svg class="charts" width="%d" height="%d" viewBox="0 0 %d %d" role="img" aria-label="Wine, glasses a day, this month against last month">' % (w, h, w, h)]
    x0, base, top = 22, h - 18, 8
    sc = (base - top) / 4.0
    for v in (0, 2, 4):
        y = base - v * sc
        o.append('<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="var(--line)"/><text x="14" y="%.1f" text-anchor="end">%d</text>' % (x0, y, w, y, y + 3.5, v))
    bw = (w - x0) / 31.0
    for i, v in enumerate(days):
        if v:
            o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="2" fill="var(--d2)" stroke="var(--i2)" stroke-width="1"/>' % (x0 + i * bw + 1.5, base - v * sc, bw - 3, v * sc))
    y14, y18 = base - 1.4 * sc, base - 1.8 * sc
    o.append('<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="var(--muted)" stroke-width="1.6" stroke-dasharray="5 4"/>' % (x0, y14, w, y14))
    o.append('<line x1="%d" y1="%.1f" x2="%.1f" y2="%.1f" stroke="var(--i2)" stroke-width="2.2"/>' % (x0, y18, x0 + 17 * bw, y18))
    for d in (1, 8, 15, 22, 29):
        o.append('<text x="%.1f" y="%d" text-anchor="middle">%d</text>' % (x0 + (d - .5) * bw, h - 4, d))
    o.append('</svg>')
    return ''.join(o)


def drinking_first():
    t = '<div class="me">am I drinking more than last month?</div>'
    t += blk('text', '<div class="say">A little. Wine is your only alcohol habit, and it is up.</div>')
    t += blk('stat', '<div class="card"><div class="sub k2" style="font-weight:600">Wine &middot; glasses a day</div>'
             '<div class="stat"><b>1.8</b><span>this month, up from <b style="font:500 15px var(--f-mono)">1.4</b> last month</span></div></div>')
    t += blk('chart', '<div class="card">' + wine_chart() +
             '<div class="sub" style="margin-top:4px"><span class="k2" style="font-weight:600">&#9632; Dec so far</span> &nbsp; '
             '<span style="font-weight:600">&#9473; 1.8 average</span> &nbsp; &#9476; Nov 1.4</div></div>')
    t += blk('link', '<div class="chips">' + chip('Open Wine in History &rsaquo;') + chip('Open Sat 12 Dec &rsaquo;') + '</div>')
    t += blk('replies', '<div class="chips">' + chip('Why?') + chip('Show by weekday') + '</div>')
    t += foot_phone()
    return t


def drinking_why():
    t = '<div class="blk" style="opacity:.5">' + '<div class="chips">' + chip('Open Wine in History &rsaquo;') + chip('Open Sat 12 Dec &rsaquo;') + '</div></div>'
    t += '<div class="foot" style="opacity:.6"><i></i>On this phone</div>'
    t += '<div class="me">Why?</div>'
    t += blk('text', '<div class="say">Most of the rise is on evenings after a short night. Your Fridays and Saturdays look the same as November.</div>')
    t += blk('finding', '<div class="card"><div class="sub" style="font-weight:600;letter-spacing:.3px">FINDING &middot; PATTERNS</div>'
             '<h4 style="margin-top:3px">After under 6 hours&rsquo; sleep, you have about 1 more glass of wine that evening.</h4>'
             '<div class="sub" style="margin-top:4px">Clear &middot; 9 short nights against 33 others, last 6 weeks</div>'
             '<div class="btns"><span class="btn">Why?</span><span class="btn">Try it</span></div></div>')
    t += blk('link', '<div class="chips">' + chip('Open Patterns &rsaquo;') + chip('Open Trends: Wine &rsaquo;') + '</div>')
    t += blk('replies', '<div class="chips">' + chip('What could I try?') + chip('Show the short nights') + '</div>')
    t += foot_claude('habits, health, findings', '42 days of wine totals, 42 nights of sleep summaries, 2 findings. No notes, no mood.')
    return t


def dinners():
    rows = [('Mon', 'Salmon traybake', 'You cook &middot; use first: spinach'),
            ('Tue', 'Chickpea and spinach curry', 'Partner cooks &middot; use first: spinach'),
            ('Wed', 'Leftover curry, rice', 'No cooking'),
            ('Thu', 'Chicken thighs, roast veg', 'You cook &middot; after your session'),
            ('Fri', 'Tomato pasta, salad', 'Partner cooks'),
            ('Sat', 'Fish tacos', 'Together'),
            ('Sun', 'Roast chicken', 'You cook &middot; makes Monday&rsquo;s lunch')]
    t = '<div class="me">plan dinners for the week</div>'
    t += blk('text', '<div class="say">A week that uses what you have. The spinach and the salmon go first.</div>')
    t += blk('mealPlanPreview', '<div class="card"><div class="hrow" style="justify-content:space-between"><h4>Dinners, 14 to 20 Dec</h4>'
             '<span class="sub">Draft</span></div>'
             + ''.join('<div class="mp"><b>%s</b><div><div class="t">%s%s</div><div class="s">%s</div></div></div>' % (d, m, '', s) for d, m, s in rows)
             + '<div class="sub" style="border-top:1px solid var(--line);padding-top:7px;margin-top:2px">9 things to buy &middot; inside your &ldquo;buy a few things&rdquo; setting</div></div>')
    t += blk('confirm', '<div class="btns" style="margin-top:0"><span class="btn fill">Save plan</span><span class="btn">Change</span></div>')
    t += blk('link &middot; button', '<span class="btn wide">Open the full meal plan<span>&rsaquo;</span></span>')
    t += blk('link &middot; chip', '<div class="chips">' + chip('Open shopping list (9) &rsaquo;') + '</div>')
    t += blk('replies', '<div class="chips">' + chip('Swap Thursday') + chip('No fish this week') + chip('Buy less') + '</div>')
    t += foot_claude('food, training')
    return t


def short_thread():
    t = '<div class="me">had two coffees and a 7 for mood</div>'
    t += '<div class="blk"><div class="say">Logged 2 coffees and your mood.</div></div>'
    t += receipt_two().replace('<span class="tag">receipt</span>', '')
    t += '<div class="blk"><div class="chips">' + chip('What was going on?') + chip('Log something else') + '</div></div>'
    t += foot_phone()
    return t


def coach_tab_open(thread):
    tabs = ['today', 'history', 'training', 'coach']
    comp = ('<div class="comp" style="padding-bottom:8px"><div class="cfrow"><div class="cf">Ask or tell your coach<span class="mic">%s</span></div></div></div>' % ICON['mic'])
    return (status('15:31') + '<div class="chd" style="padding-top:8px"><h2>Coach</h2><span></span></div><div class="thread">%s</div>%s' % (thread, comp)
            + bar('paper', tabs, on='coach', field=False))


# ---------------------------------------------------------------- fan, consent, history

def wedge(cx, cy, r0, r1, a0, a1, fill, stroke, label, sub, ink='#120F0C', bead=None):
    def pt(r, a):
        return (cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a)))
    g = 1.2
    p = [pt(r1, a0 + g * 60 / r1), pt(r1, a1 - g * 60 / r1), pt(r0, a1 - g * 60 / r0), pt(r0, a0 + g * 60 / r0)]
    d = 'M%.1f %.1fA%d %d 0 0 1 %.1f %.1fL%.1f %.1fA%d %d 0 0 0 %.1f %.1fZ' % (p[0][0], p[0][1], r1, r1, p[1][0], p[1][1], p[2][0], p[2][1], r0, r0, p[3][0], p[3][1])
    mx, my = pt((r0 + r1) / 2.0, (a0 + a1) / 2.0)
    o = '<path d="%s" fill="%s" stroke="%s" stroke-width="1.5"/>' % (d, fill, stroke)
    o += '<text x="%.1f" y="%.1f" text-anchor="middle" font-size="15" font-weight="700" fill="%s">%s</text>' % (mx, my - 1, ink, label)
    o += '<text x="%.1f" y="%.1f" text-anchor="middle" font-size="13" font-weight="500" fill="%s" opacity=".85">%s</text>' % (mx, my + 16, ink, sub)
    return o


def fan():
    cx, cy = 337, 727
    o = ['<div class="fanwrap"><div class="scrim" style="background:rgba(29,28,26,.55)"></div>'
         '<svg width="390" height="844" viewBox="0 0 390 844" style="position:absolute;inset:0;z-index:2" role="img" aria-label="Log fan">']
    span = (178, 272)

    def ring(r0, r1, items):
        n = len(items)
        step = (span[1] - span[0]) / float(n)
        return ''.join(wedge(cx, cy, r0, r1, span[0] + i * step, span[0] + (i + 1) * step, *it) for i, it in enumerate(items))
    paper, line = '#FFFFFF', 'rgba(29,28,26,.55)'
    o.append(ring(52, 138, [('#FFB347', '#8F5600', 'Coffee', '+1 cup'), ('#FF7A59', '#B03E1C', 'Wine', '+1 glass'), ('#E8505B', '#B42A37', 'Vape', '+1')]))
    o.append(ring(146, 232, [(paper, line, 'Urge', 'right now', '#1D1C1A'), (paper, line, 'Mood', 'the wheel', '#1D1C1A'),
                             (paper, line, 'Food', 'a meal', '#1D1C1A'), (paper, line, 'Workout', 'by hand', '#1D1C1A')]))
    o.append(ring(240, 326, [(paper, line, 'Weight', '81.4 kg last', '#1D1C1A'), (paper, line, 'Note', 'about today', '#1D1C1A'),
                             ('#1D1C1A', '#1D1C1A', 'Type or say it', 'opens the coach', '#F6F4EF')]))
    o.append('</svg><div class="hint">Tap a habit to log one now. Hold for the amount.<br>Logging to <b>today, Thu 10 Dec</b></div></div>')
    return ''.join(o)


def fan_screen():
    base = day10_afternoon('paper')
    base = base.replace('<span class="logb" aria-label="Log">%s</span>' % ICON['plus'],
                        '<span class="logb" aria-label="Close" style="z-index:35">%s</span>' % ICON['x'])
    # the bar must sit above the scrim so the Log button stays live
    return base.replace('<div class="bar">', fan() + '<div class="bar" style="z-index:32;background:none;border-color:transparent"><style>.fanbar .cf,.fanbar .tabs{visibility:hidden}</style>', 1).replace('class="bar" style="z-index:32', 'class="bar fanbar" style="z-index:32')


def consent():
    areas = [('Habits and urges', 'names, amounts, times'), ('Food', 'meals, kitchen, plan'), ('Training', 'plan, sessions, weights'),
             ('Mood', 'check-ins and words'), ('Notes', 'what you wrote, on entries and days'),
             ('Health', 'daily summaries (sleep, steps, heart rate, workouts)'), ('Calendar', 'busy times only, never titles'),
             ('Findings', 'what Patterns has found')]
    rows = ''.join('<div class="ar"><span class="tick" style="width:24px;height:24px" role="checkbox" aria-checked="true">%s</span><div><b>%s</b><span>%s</span></div><i>&#9662;</i></div>'
                   % (ICON['check'], a, b) for a, b in areas)
    body = ('<div class="cs"><h2>Let the coach read your journal?</h2>'
            '<p>Some questions are answered by Claude, a model run by Anthropic. To answer, Penchant sends it what the question needs '
            'from the areas you leave ticked. Nothing is sent for anything the phone can answer itself.</p>'
            + rows +
            '<div class="never"><b>Never sent:</b> your keys, your places, your photo library, Reminders, raw Health samples.<br>'
            'Every answer says what it read. Change this any time in Settings &rsaquo; What leaves the device.</div>'
            '<div class="btns" style="margin-top:12px"><span class="btn fill" style="flex:1;min-height:48px;font-size:16px">Allow</span>'
            '<span class="btn" style="flex:1;min-height:48px;font-size:16px">Not now</span></div></div><div class="home"></div>')
    peek = '<div class="peek" style="height:8px"></div>'
    return status('09:12') + '<div class="scrim"></div>' + peek + '<div class="sheet"><div class="grab"></div>' + body + '</div>'


def trends():
    vals = [3, 2, 3, 4, 2, 3, 3, 3, 4, 3, 2, 2, 3, 5, 3, 3, 2, 4, 3, 3, 3, 2, 3, 4, 4, 3, 2, 3, 3, 3]
    w, h = 326, 170
    x0, base, top = 22, h - 20, 8
    sc = (base - top) / 6.0
    o = ['<svg class="charts" width="%d" height="%d" viewBox="0 0 %d %d" role="img" aria-label="Coffee, cups a day, last 30 days">' % (w, h, w, h)]
    for v in (0, 2, 4, 6):
        y = base - v * sc
        o.append('<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="var(--line)"/><text x="14" y="%.1f" text-anchor="end">%d</text>' % (x0, y, w, y, y + 3.5, v))
    bw = (w - x0) / 30.0
    for i, v in enumerate(vals):
        over = v > 3
        o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="2" fill="var(--d1)" stroke="var(--i1)" stroke-width="%s"/>' % (
            x0 + i * bw + 1.3, base - v * sc, bw - 2.6, v * sc, 2 if over else 1))
    pts = []
    for i in range(len(vals)):
        lo = max(0, i - 6)
        m = sum(vals[lo:i + 1]) / float(i + 1 - lo)
        pts.append('%.1f,%.1f' % (x0 + (i + .5) * bw, base - m * sc))
    o.append('<polyline points="%s" fill="none" stroke="var(--text)" stroke-width="2.2" stroke-linejoin="round"/>' % ' '.join(pts))
    yl = base - 3 * sc
    o.append('<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="var(--i1)" stroke-width="1.6" stroke-dasharray="5 4"/>' % (x0, yl, w, yl))
    for i, lab in ((0, '11 Nov'), (10, '21 Nov'), (20, '1 Dec'), (29, '10 Dec')):
        o.append('<text x="%.1f" y="%d" text-anchor="%s">%s</text>' % (x0 + (i + .5) * bw, h - 4, 'end' if i == 29 else ('start' if i == 0 else 'middle'), lab))
    o.append('</svg>')
    chart = ''.join(o)
    hours = [0, 0, 0, 0, 0, 0, 2, 9, 14, 12, 7, 5, 4, 8, 9, 5, 3, 1, 0, 0, 0, 0, 0, 0]
    hb = ''.join('<rect x="%.1f" y="%.1f" width="10" height="%.1f" rx="2" fill="var(--d1)" stroke="var(--i1)" stroke-width="%s"/>' % (
        6 + i * 13.3, 44 - v * 2.8, max(v * 2.8, 1.5), 2 if v >= 12 or v == 9 and i == 7 else .8) for i, v in enumerate(hours))
    hsvg = ('<svg class="charts" width="326" height="60" viewBox="0 0 326 60" role="img" aria-label="When it happens">%s'
            '<text x="6" y="57">00</text><text x="86" y="57">06</text><text x="166" y="57">12</text><text x="246" y="57">18</text></svg>' % hb)
    body = ('<div class="nav"><a>%s History</a><a style="text-decoration:underline;text-underline-offset:3px">Make a report</a></div>'
            '<div class="h1">Trends</div>'
            '<div class="pills">%s%s%s%s</div>'
            '<div class="seg"><span>7 days</span><span class="on">30 days</span><span>90 days</span><span>1 year</span><span>All time</span></div>'
            '<div class="pane" style="padding:12px 14px">%s'
            '<div class="sub" style="font:400 13px/18px var(--f-text);color:var(--muted);margin-top:4px">'
            '<span style="color:var(--text);font-weight:600">&#9473; 7-day average</span> &nbsp; <span class="k1" style="font-weight:600">&#9476; your line, 3 a day</span><br>Tap a day to open it.</div>'
            '<div class="figs"><div><b>90</b>total</div><div><b>3.0</b>a day</div><div><b>5</b>peak</div><div><b>6</b>days over</div></div></div>'
            '<div class="sec" style="margin-top:14px">When it happens</div>'
            '<div class="pane" style="padding:12px 14px">%s<div style="font:400 14px/20px var(--f-text);margin-top:6px">Busiest at 07:00 to 10:00. 62%% before noon.</div></div>'
            % (ICON['left'].replace('<svg', '<svg width="16" height="16" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"'),
               '<span class="chip fill"><i class="bd b1"></i>Coffee</span>', habit_chip(2, 'Wine'), habit_chip(3, 'Vape'), chip('All'), chart, hsvg))
    return status('15:34') + '<div class="content">%s</div>' % body + bar('paper', ['today', 'history', 'training'], on='history')


# ---------------------------------------------------------------- pages

PAGES = []


def reg(fname, title, what, section, lean='', two=False):
    PAGES.append((fname, title, what, section, lean, two))


def build():
    page('today-day1.html', 'Today, 07:00, day 1',
         'Signed up last night, chose habits only (Coffee and Wine), nothing logged. One Need, no strip, an empty dial, two tabs.',
         [(phone('paper', day1()), '<b>today-and-needs.md &sect;1, day 1.</b> One row: &ldquo;Log your first one.&rdquo; No key, Health, check-in or training prompt. The coach field and Log sit above the two tabs.', 0)])
    reg('today-day1.html', 'Today, day 1', 'Today at 07:00 the morning after sign-up: one Need, no strip, an empty dial, two tiles, two tabs.',
        'today-and-needs.md §1 (day 1 fixture), §5 (the bar)', 'Drawn on a lean: the visible +1 on each tile.')

    page('today-day10.html', 'Today, 07:00, day 10',
         'Habits and Training; check-ins on; a session yesterday evening; a Watch. Three Needs, the last-night strip, the session marked on the dial at 18:00.',
         [(phone('paper', day10()), '<b>As opened.</b> Needs, the strip, then the day. The dot on Today shows a Closing Need (the next-morning check). Tiles sit just below the fold.', 0),
          (phone('paper', day10(scroll=330)), '<b>Scrolled.</b> The dial with the session in ink on the rim, and the three habit tiles with a 7-day spark and a visible +1.', 0)])
    reg('today-day10.html', 'Today, day 10', 'Three Needs answered in the row, the last-night strip, the dial with the 18:00 session on its rim; second frame scrolled to the tiles.',
        'today-and-needs.md §1 (day 10 fixture), §3 (strip rank 2), §4', 'Drawn on a lean: the visible +1 on each tile.', True)

    page('today-day100.html', 'Today, 07:00, day 100 (a Monday)',
         'Habits, Training and Food; consent given; Sunday was heavy. Five Needs in two tiers fill the first screen; the strip and the day follow on scroll.',
         [(phone('paper', day100()), '<b>As opened.</b> Today tier, then Catch-up. Five rows push the strip and dial below the fold; type is not shrunk to fit.', 0),
          (phone('paper', day100(scroll=500)), '<b>Scrolled.</b> The comparison strip, the dial with the 07:30 session on the rim, and the tiles. Tonight&rsquo;s dinner joins Needs at 16:00, not now.', 0)])
    reg('today-day100.html', 'Today, day 100', 'Five Needs in the Today and Catch-up tiers, with a number field, a text field and steppers in the rows; second frame scrolled to the strip and the day. Four tabs.',
        'today-and-needs.md §1 (day 100 fixture), §2 (tiers)', 'Drawn on leans: the comparison wording in the strip, &ldquo;Guess this week&rdquo;, the tile +1.', True)

    page('today-terminal.html', 'Today, day 10, Terminal',
         'The same screen as a green CRT: panes with corner legs, bracketed commands, the tmux bar, the radar scope on the dial, glyph rain behind, scanlines, vignette and the refresh band over everything (CSS stand-ins for the planned shaders; motion held as under Reduce Motion).',
         [(phone('terminal', day10('terminal')), '<b>As opened.</b> The primary command is the solid block with its cursor. Readable text is phosphor or ANSI bright black; dim green is decoration only.', 0),
          (phone('terminal', day10('terminal', scroll=330)), '<b>Scrolled.</b> The radar beam held at two o&rsquo;clock, square habit marks, the tmux windows and the Log block.', 0)], dark=True)
    reg('today-terminal.html', 'Today in Terminal', 'Day 10 as the green CRT: panes, bracketed commands, tmux bar, radar-scope dial, glyph rain, scanlines and vignette.',
        'themes-and-design.md §7; keep-themes.md §4', 'The coach field as a prompt line is new; the old still has no field.', True)

    page('today-neon.html', 'Today, day 10, Neon',
         'The same screen as a lit sign: pink and cyan tubes, dusk-rimmed cards on dark glass, the outrun night behind (sun, mountains, grid), the gradient ring and held comet on the dial, fine scanlines and a vignette over everything (CSS stand-ins for the planned shaders).',
         [(phone('neon', day10('neon')), '<b>As opened.</b> The filled button is the pink sign box; other answers are cyan outlines. Text stays the pale ink on dark glass.', 0),
          (phone('neon', day10('neon', scroll=330)), '<b>Scrolled.</b> The dial ring in the pink, violet and cyan sweep with 24 cyan ticks; the sun and grid show between the cards.', 0)], dark=True)
    reg('today-neon.html', 'Today in Neon', 'Day 10 as the synthwave sign: tubes, outrun backdrop, gradient dial ring with the comet, scanline veil.',
        'themes-and-design.md §7; keep-themes.md §5', '', True)

    thread = short_thread()
    page('coach-field.html', 'Navigation option A: the coach field above the bar',
         'The plan&rsquo;s lean. The coach is not a tab: a field sits above the tabs on every place, and the conversation rises over wherever the person is. Compare with <a href="coach-tab.html">option B</a>; the content is the same.',
         [(phone('paper', day10_afternoon('paper')), '<b>At rest.</b> Field and Log above three tabs. The coach is one tap away from every place, and the tabs are only places.', 0),
          (phone('paper', coach_sheet('15:31', thread)), '<b>Conversation open.</b> A sheet over Today, which stays underneath with its scroll. The composer keeps the Log button. A card&rsquo;s link closes the sheet and opens the place.', 0)])
    reg('coach-field.html', 'Option A: coach field', 'The coach as a field above the tabs on every place; the conversation rises as a sheet over the current place.',
        'README §3 (Coach), §3a.10; today-and-needs.md §5', 'Jack&rsquo;s choice between this and option B.', True)

    page('coach-tab.html', 'Navigation option B: a Coach tab',
         'The alternative. The coach is a fourth place in the bar; Log sits at the bar&rsquo;s trailing edge. Compare with <a href="coach-field.html">option A</a>; the content is the same.',
         [(phone('paper', day10_afternoon('paper', field=False, tabs=['today', 'history', 'training', 'coach'])), '<b>At rest.</b> A shorter bar and more of Today. The coach is a tap away, but asking means leaving the place you are in.', 0),
          (phone('paper', coach_tab_open(thread)), '<b>Conversation open.</b> A full page with the bar still live. Today is not underneath; coming back is a tab switch.', 0)])
    reg('coach-tab.html', 'Option B: Coach tab', 'The same content with the coach as a tab and Log in the tab row; the conversation is a full page.',
        'README §3 (the fallback named there)', 'Jack&rsquo;s choice between this and option A.', True)

    page('coach-two-coffees.html', '&ldquo;had two coffees and a 7 for mood&rdquo;',
         'Answered by the phone tier: instant, free, offline, nothing sent to Claude. Two things were said, so a card to check comes first; saving gives one receipt with Undo. Labels in the margin are the message-kit block names.',
         [(phone('paper', coach_sheet('09:10', two_coffees_review())), '<b>1. The card to check.</b> One row per thing said. &ldquo;Two coffees&rdquo; is one entry of 2. Nothing is written until Save.', 1),
          (phone('paper', coach_sheet('09:10', two_coffees_done())), '<b>2. After Save.</b> One receipt: was and now, Undo and Change. Quick replies that fit the item. The footer says which tier answered.', 1)])
    reg('coach-two-coffees.html', '&ldquo;Two coffees and a 7 for mood&rdquo;', 'The phone tier: a review card to check, then one receipt with Undo and Change, quick replies, and the &ldquo;On this phone&rdquo; marker.',
        'coach-kit-and-actions.md §5.2, §6.1; logging-and-inputs.md §6; coach-brain.md §9', 'A mood as a number is not in the plan (see the report).', True)

    page('coach-drinking.html', '&ldquo;am I drinking more than last month?&rdquo;',
         'The count and comparison are answered on the phone with the Trends chart. &ldquo;Why?&rdquo; goes to Claude under the consent, and that reply says what it read. The allowance shows only as one quiet line when it runs low: no count, no cost.',
         [(phone('paper', coach_sheet('20:14', drinking_first(), date='Thu 17 Dec')), '<b>1. The phone answers.</b> A stat, the Trends chart (live, not a picture), link chips into History and a day, and quick replies.', 1),
          (phone('paper', coach_sheet('20:15', drinking_why(), date='Thu 17 Dec', note='Claude is nearly done for today. Logging and lookups are unaffected.')),
           '<b>2. &ldquo;Why?&rdquo;, answered by Claude.</b> A finding card as on Patterns, links, and the &ldquo;what I read&rdquo; footer opened to its counts. Above the composer, the allowance line.', 1)])
    reg('coach-drinking.html', '&ldquo;Am I drinking more?&rdquo;', 'Phone tier: stat, inline chart, link chips, replies. Then &ldquo;Why?&rdquo; by Claude: finding card, links, the &ldquo;what I read&rdquo; footer, and the allowance as one quiet line.',
        'coach-kit-and-actions.md §6.2; coach-brain.md §8, §9', 'Drawn on a lean: comparison wording (&ldquo;up from 1.4&rdquo;).', True)

    page('coach-dinners.html', '&ldquo;plan dinners for the week&rdquo;',
         'Answered by Claude&rsquo;s meal-plan specialist. The reply is a plan to look over, a button to save it, a button that opens the full meal plan page, and quick replies. No training profile is needed.',
         [(phone('paper', coach_sheet('17:42', dinners(), top=True)), '<b>1. The reply arrives.</b> One line of words, then the plan to look over: seven dinners with who cooks and what to use first.', 1),
          (phone('paper', coach_sheet('17:42', dinners())), '<b>2. Scrolled to the end.</b> Save applies the plan with Undo. The wide button pushes the meal plan page in Food; the chip opens the shopping list. The footer says what Claude read.', 1)])
    reg('coach-dinners.html', '&ldquo;Plan dinners for the week&rdquo;', 'Claude tier: a meal plan preview card, Save plan and Change, a full-width button to the meal plan page, a shopping-list chip, quick replies, the &ldquo;what I read&rdquo; footer.',
        'coach-kit-and-actions.md §5.2 (mealPlanPreview), §6.3', '', True)

    page('log-fan.html', 'The Log fan, open over Today',
         'One button on every screen. The fan opens from it: the person&rsquo;s habits nearest the thumb, then urge, mood, food and workout, then weight, a note and &ldquo;type or say it&rdquo;.',
         [(phone('paper', fan_screen()), '<b>logging-and-inputs.md &sect;1.</b> Tap a habit wedge to log one now; hold for the amount sheet. The fan names the day it logs to. Mood, weight and workout are there for everyone.', 0)])
    reg('log-fan.html', 'The Log fan', 'The fan open from the Log button over Today at 15:30: three habit wedges, then Urge, Mood, Food, Workout, then Weight, Note and &ldquo;Type or say it&rdquo;.',
        'logging-and-inputs.md §1; README §3 (Log)', 'The three-ring layout is this mock-up&rsquo;s (see the report).')

    page('consent.html', 'The one consent',
         'Shown the first time a request needs Claude, and again any time from Settings. Every area starts ticked and can be unticked; each row opens to one more sentence and an example of what is sent.',
         [(phone('paper', consent()), '<b>coach-brain.md &sect;9, words as written there.</b> Eight areas, what is never sent, and where to change it. Allow and Not now are the same size.', 0)])
    reg('consent.html', 'The one consent', 'The consent sheet: eight ticked areas in plain words, what never leaves the device, Allow and Not now.',
        'coach-brain.md §9; README §1 decision 2', 'The Calendar row waits on whether Calendar is rebuilt as an input.')

    page('history-trends.html', 'Trends, a page inside History',
         'Trends is a page pushed inside History, so the bar stays live. One habit, a range that includes All time, the person&rsquo;s line, the figures, and when it happens. Make a report is on the page.',
         [(phone('paper', trends()), '<b>Layout is this mock-up&rsquo;s; history-and-settings.md is not written yet.</b> It follows the feature-map verdicts: an All time range, Share from where you look, a day opens from the chart.', 0)])
    reg('history-trends.html', 'Trends in History', 'A Trends page for Coffee over 30 days: bars, 7-day average, the personal line, four figures, the hour profile, &ldquo;Make a report&rdquo;.',
        'today-and-needs.md §5; feature-map trends rows 10, 11, 13, 14 (history-and-settings.md not yet written)')

    groups = [('Today, the default light theme', ['today-day1.html', 'today-day10.html', 'today-day100.html']),
              ('Today in the two kept themes', ['today-terminal.html', 'today-neon.html']),
              ('The navigation choice', ['coach-field.html', 'coach-tab.html']),
              ('The coach', ['coach-two-coffees.html', 'coach-drinking.html', 'coach-dinners.html', 'consent.html']),
              ('Logging and History', ['log-fan.html', 'history-trends.html'])]
    by = dict((p[0], p) for p in PAGES)
    out = ['<h1 class="pg">Penchant rebuild: screen mock-ups</h1>'
           '<p class="pg">Static mock-ups of the rebuilt app&rsquo;s key screens, drawn from the plan in this folder&rsquo;s parent. Each phone is 390 by 844 points. '
           'Content is made up: a person tracking coffee, wine and vaping, with mood, some training and food. Fonts are system stand-ins for the Red Hat faces. '
           'Amber notes mark what is drawn on a lean still waiting on Jack.</p>']
    for g, files in groups:
        out.append('<h2 class="grp">%s</h2><div class="grid">' % g)
        for f in files:
            _, title, what, section, lean, two = by[f]
            out.append('<div class="thumb%s"><a class="fr" href="%s"><iframe src="%s" loading="lazy" tabindex="-1" title="%s"></iframe></a>'
                       '<div class="tx"><h3><a href="%s">%s</a></h3><p>%s</p><p class="sec2">Follows: %s</p>%s</div></div>'
                       % ('' if two else ' one', f, f, title, f, title, what, section, '<p class="lean">%s</p>' % lean if lean else ''))
        out.append('</div>')
    write('index.html', 'Penchant rebuild: screen mock-ups', ''.join(out))


if __name__ == '__main__':
    build()
