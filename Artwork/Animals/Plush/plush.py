#!/usr/bin/env python3
"""SunWidget | The Felt Cabinet — original animal illustrations.
Rebuild: python3 plush.py --out Plush [Rat ...]
Dependencies: Pillow, numpy and Inkscape CLI (no network, fonts, or other art).
Coordinates are drawn in a 180×160 sketch space, then staged on a shared baseline.
"""
import argparse,io,math,subprocess,tempfile
from pathlib import Path
from PIL import Image,ImageFilter
import numpy as np

SPECS=['Rat','Ox','Tiger','Rabbit','Dragon','Snake','Horse','Goat','Monkey','Rooster','Dog','Pig','Penguin','Otter']
# Warm reflected shadow, neutral midtone, soft overhead light.
PALETTE={
'graphite':('373743','565666','82818b'),'blue':('566276','86939d','b5c4c5'),'wheat':('a97854','d8ad83','f4d9ab'),
'cream':('bca78d','ecdfc6','fff1d9'),'snow':('afa4a4','ded8d1','fff5e7'),'fox':('a34e32','d08447','f2b66a'),
'clay':('7d433c','ab6a50','d89670'),'cocoa':('543c3b','875c4d','b88567'),'gold':('a97629','d7a445','f6ce78'),
'pink':('ac6374','dc94a3','f7bfca'),'rose':('a36c71','cf8d8a','ebada1'),'peach':('af8169','ddb19a','f8d8bd'),
'aqua':('4d766c','7caa90','b4d2aa'),'pale':('8d9b6e','bfcb96','dce3b4'),'red':('975252','cc7567','ef9a81'),
'teal':('365965','617e85','8eaaa6'),'black':('373039','494049','645760'),'mane':('754a43','a36449','cc8c5b'),
'lilac':('897b91','afa5b0','cdc4ca'),'ear':('b78d83','d9aaa0','efd0bb')
}
P=[];col=None
def mat(c): return ('url(#'+c+')') if c in PALETTE else c
def sh(d,c):
    P.append(f'<path d="{d}" fill="{mat(c)}"/>')
def ell(x,y,rx,ry,c,deg=0):
    P.append(f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{mat(c)}" transform="rotate({deg} {x} {y})"/>')
def ln(d,c,w=1.3,dash=None,opacity=1):
    P.append(f'<path d="{d}" fill="none" stroke="{mat(c)}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" opacity="{opacity}"'+(f' stroke-dasharray="{dash}"' if dash else '')+'/>')
def seam(d): ln(d,'#5c4449',.72,'1.6 1.8',.34)
def stitch(d,light=False): ln(d,'#fff1d2' if light else '#6b4d48',1.15,'2 2.7',.5 if light else .45)
def eye(x,y,s=1):
    # A softened embroidered almond with warm stitch rim and one satin glint.
    P.append(f'<g transform="translate({x} {y}) scale({s})">')
    sh('M-3.2 -.4 Q-2.8 -4.25 .35 -4.15 Q3.35 -4 3.45 -.65 Q3.7 2.9 .85 3.7 Q-2.55 4.1 -3.2 -.4Z','black')
    ln('M-1.8 -2.5 Q-.6 -3.15 .25 -2.9','#fae5c6',.85)
    P.append('</g>')
def inner_ear(x,y,rx,ry,deg,c='rose'): ell(x,y,rx,ry,c,deg)
def cheek(x,y,sz=1):
    for dx,dy,r in [(-2,0,.9),(.9,-.8,.72),(2.3,.9,.58)]: ell(x+dx*sz,y+dy*sz,r*sz,r*.7*sz,'#ac7870')
def whisk(x,y):
    ln(f'M{x} {y} q-6 -2 -9 -1.6 m9 3 q-5 .6 -8 2','#685654',.8,opacity=.85)
def legs(c='clay',hoof='cocoa',ys=131,drop=0):
    # Visible fore and hind legs carry into belly edge; far legs behind.
    for x,y in [(73,ys-4+drop),(122,ys-5+drop)]:
        sh(f'M{x-7} {y-28} q8 -4 14 0 l-2.3 25 q-1.5 5 -8 4 q-3.2 -.6 -3.8 -4Z',c)
        sh(f'M{x-4} {y-2.8} q4.5 1.8 9.5 -.4 q1 5 -3.3 6 q-5 .8 -6.5 -1.5Z',hoof)
def nearlegs(c='wheat',hoof='cocoa',ys=135):
    for x in [63,111]:
        sh(f'M{x-7.5} {ys-28} q4 -5 14.5 -.5 q3 8 -1.7 18 q-.5 2.5 -.1 7 q-.4 5 -6.7 5.5 q-5.8 -.3 -6.3 -5.3 q2 -10 .3 -15Z',c)
        sh(f'M{x-7.5} {ys-2.7} q5 1.4 13 .2 q1 4 -2 6 q-5.5 2.8 -10.3 -.2Z',hoof)
        ln(f'M{x-5.5} {ys-.8} q2 .4 3.5 .4','#e0c3a3',.65,opacity=.7)
def body(c):
    sh('M61 81 C70 73 77 70 93 72 C117 66 137 77 139 96 C142 111 133 121 120 124 C102 132 78 130 65 123 C49 116 49 95 61 81Z',c)
def paw(x,y,c,deg=0):
    ell(x,y,8.0,4.2,c,deg)
    ln(f'M{x-2.7} {y+1.3} l-1 1.25 m4.1 -1.3 l-.75 1.15','#6e514c',.65,opacity=.7)
def tuft(d,c): sh(d,c)
def rat():
    ln('M121 115 C153 127 162 95 151 83 C145 74 134 77 136 81.5','#bd8e8e',4.15)
    ln('M123 115 C153 125 159 96 150 84','#dda8a2',1.5)
    paw(101,130,'ear')
    sh('M61 108 Q68 111 71 119 Q73 124 68 129 Q65 133 58 131 Q56 129 61 126 Q61 120 56 115Z','lilac');paw(64,130,'ear')
    sh('M32 96 C33 89 43 74 58 68 C74 58 98 66 114 75 C130 83 137 103 127 119 C118 132 103 132 85 129 C69 126 53 119 47 113 C43 108 34 108 29 104 C24 101 26 99 32 96Z','blue')
    sh('M33 99 Q43 101 52 96 Q65 94 78 107 Q89 119 104 123 Q77 129 61 116 Q53 108 42 106 Q34 105 33 99Z','cream')
    ell(57,65,12,17,'lilac',-14);inner_ear(56,64,7.3,11,-15,'ear')
    ell(77,69,16,19,'blue',16);inner_ear(78,68,9.4,12.2,20,'ear');seam('M76 59 Q87 60 84 71')
    ell(29,101,4,2.8,'cocoa',-19);eye(49,88,.86);whisk(37,101);cheek(44,100,.8)
    sh('M90 113 Q96 113 103 121 Q108 126 115 126 Q120 128 116 131 Q105 134 98 131 L89 125Z','blue');paw(103,132,'ear')
    ln('M58 109 Q54 118 48 118','#8e9c9f',4.4);paw(49,119,'ear',-14)
    seam('M94 84 Q122 87 125 104')
def ox():
    ln('M126 82 Q148 85 142 107','#967355',3.5);sh('M143 102 Q150 108 141 114 Q136 111 139 105Z','cocoa')
    legs(drop=6);nearlegs('wheat');body('wheat')
    sh('M79 57 Q93 49 93 38 Q92 35 90 37 Q87 44 75 47Z','cream')
    sh('M49 66 Q41 65 37 56 Q33 48 35 37 Q36 33 37 38 Q40 47 50 48 Q56 48 60 54Z','cream')
    sh('M49 62 Q32 47 26 57 Q30 68 47 72Z','wheat');sh('M83 57 Q97 49 107 54 Q107 65 87 70Z','wheat')
    sh('M43 61 Q50 45 68 46 Q86 45 91 60 Q97 75 87 89 Q79 100 56 101 Q36 99 35 84 Q34 72 43 61Z','wheat')
    sh('M48 52 Q53 44 62 45 Q62 39 68 43 Q73 40 78 44 L76 47 Q82 46 84 50 Q74 55 67 55 L67 51 Q61 57 56 57 L57 52Z','clay')
    sh('M36 79 Q39 72 50 73 Q58 74 64 78 Q74 81 73 89 Q71 98 52 98 Q34 96 34 87Z','peach')
    eye(49,69,.8);eye(73,69,.94);ell(41,84,2.1,3,'cocoa',-20);ell(58,85,2.4,3,'cocoa',14)
    ln('M42 91 Q49 95 57 92','#9f7465',1);seam('M99 80 Q120 75 131 93')
def tiger():
    ln('M112 111 C140 121 151 102 143 87 Q140 82 137 85','fox',9);ln('M144 92 l.7 3.8 m-4.8 10.4 l-2 2.2','#685146',4.2)
    # Seated rump and side paw; tiger's large mitten paws.
    ell(97,103,33,29,'fox',20);ell(89,112,22,19,'cream',5);paw(111,131,'fox')
    sh('M72 105 Q64 119 66 126 Q65 129 59 130 Q56 134 63 136 Q75 138 79 132 L85 113Z','fox');paw(71,133,'wheat')
    ell(48,52,10,11,'black',-25);ell(48,52,6.3,6.7,'ear',-25);ell(86,47,12,12,'black',18);ell(86,46,7,7,'ear',18)
    sh('M36 68 Q36 52 53 47 Q70 39 87 50 Q99 57 100 75 L104 81 L99 83 L102 86 Q96 98 77 104 Q60 109 47 101 L41 102 L42 97 Q30 91 32 83 L35 82 Q31 75 36 68Z','fox')
    sh('M37 83 Q42 79 49 84 Q56 78 62 81 Q71 75 78 85 Q81 94 89 94 Q78 105 62 104 Q44 105 36 94Z','cream')
    for d in ['M50 49 Q54 50 60 58 Q52 56 47 51Z','M60 46 Q65 48 69 61 Q63 58 58 46Z','M75 45 Q79 47 80 52 L73 60 Q76 50 74 47Z','M34 66 Q43 65 48 70 Q40 70 34 72Z','M32 76 Q42 73 47 78 L33 83Z','M95 62 Q86 65 84 72 Q92 69 98 68Z','M100 73 Q90 74 86 81 Q93 79 101 79Z','M120 86 Q112 91 111 97 Q120 94 124 90Z','M126 98 Q120 99 116 106 Q125 104 129 103Z']:sh(d,'cocoa')
    eye(46,76,.84);eye(72,73,1);sh('M50 87 Q55 83 61 85 Q62 87 55 91 Q52 91 50 87Z','cocoa');ln('M55 90 q0 5 -4 5 m4 -5 q2 5 6 4','#7d584d',1)
    cheek(43,88,.67);cheek(67,87,.7);seam('M99 122 Q105 115 111 116')
def rabbit():
    ell(123,105,12,11,'snow');ell(90,107,34,24,'snow',4);paw(104,130,'cream')
    sh('M50 76 Q43 60 42 44 Q40 28 46 25 Q54 23 57 41 Q61 54 63 71Z','snow');sh('M46 31 Q51 32 53 46 L57 62 Q51 59 48 48Z','ear')
    sh('M63 72 C64 52 70 25 81 24 C89 27 84 42 79 54 L74 73Z','snow');sh('M80 30 Q83 32 76 48 L68 64 Q69 48 76 34Z','ear')
    sh('M38 83 Q43 67 60 66 Q79 61 88 76 Q96 91 84 102 Q75 110 58 110 Q43 110 35 102 Q27 93 38 83Z','snow')
    eye(46,85,.8);eye(67,84,.95);ell(46,96,3.1,2,'rose',-5);ln('M46 98 q1 4 5 3','#9c7772',.85);whisk(39,98);cheek(60,96)
    sh('M76 104 Q77 120 67 127 Q63 129 61 132 Q63 136 74 133 Q88 131 90 113Z','cream')
    sh('M108 108 Q126 114 118 126 Q115 131 101 132 L89 131 Q86 128 94 126 Q102 125 100 121Z','snow')
    seam('M100 112 Q107 104 115 111')
def dragon():
    # Eastern dragon: branching antlers, teal mane, whiskers, cream belly, no wings.
    sh('M94 89 Q114 84 127 98 C141 106 154 100 154 89 Q158 85 156 97 Q158 115 140 121 Q126 125 109 117 L85 112Z','aqua')
    sh('M143 105 Q151 98 149 88 L154 91 Q159 83 158 78 Q167 91 157 103 L162 102 Q154 114 140 116Z','gold')
    legs('aqua','teal',129);body('aqua');nearlegs('aqua','teal',134)
    sh('M66 68 Q84 60 99 76 L105 87 Q109 91 115 91 L111 98 Q100 106 89 98 L94 105 Q71 105 62 88Z','teal')
    for x,y in [(103,75),(114,75),(125,78)]:sh(f'M{x} {y+6} l4 -9 q1 -1 3 1 l2 8Z','gold')
    for d in ['M53 60 Q48 48 50 40 Q41 39 40 32 Q40 29 43 32 L50 35 Q51 25 54 25 Q57 25 55 35 L61 31 Q68 29 62 36 L54 41 Q54 49 61 55Z','M73 57 Q71 41 78 33 Q73 28 76 23 Q78 20 79 25 L82 28 Q89 18 92 20 Q94 22 88 30 L96 28 Q102 29 96 33 L84 36 Q76 44 80 57Z']: sh(d,'wheat')
    sh('M71 59 Q77 44 87 42 L84 47 L95 45 Q91 53 86 57 L96 54 Q88 66 81 67 L89 66 Q84 72 76 72Z','teal')
    sh('M44 63 Q49 53 62 53 Q77 46 85 61 Q96 74 84 88 Q75 96 58 92 Q41 94 30 89 Q22 84 26 75 Q30 70 42 72Z','aqua')
    sh('M27 78 Q34 75 39 80 Q45 85 54 83 Q60 79 64 85 Q65 90 61 93 Q48 98 32 92 Q25 90 26 85Z','pale')
    eye(47,69,.79);eye(68,66,.99);ell(30,77,1.8,1.1,'teal',-20);ell(38,76,1.6,1,'teal',-20)
    ln('M31 86 Q43 91 52 85','#6b8069',1.1)
    ln('M36 83 C23 83 24 71 16 71 Q11 72 13 77 M53 86 C55 97 38 104 28 100 Q24 97 28 94','#c49353',1.45)
    sh('M47 94 Q51 99 47 105 Q55 104 58 96 Q62 100 59 105 Q67 102 67 93Z','gold')
    for x,y in [(106,91),(113,95),(121,91)]:ln(f'M{x-2} {y} q1 4 4 1','#557d71',.85)
def snake():
    # Three overlapping loops (belly tiling); head rises from the near return.
    sh('M120 113 C140 116 146 101 141 91 Q138 85 143 84 Q151 86 151 100 Q153 114 138 122 L111 131Z','aqua')
    sh('M46 117 C53 100 81 97 108 100 Q129 102 137 114 Q145 128 124 133 Q96 141 65 135 Q43 134 46 117Z','aqua')
    sh('M58 116 Q74 107 97 109 Q116 109 126 114 Q108 121 84 121 Q68 121 58 116Z','teal')
    sh('M48 94 Q40 84 41 75 Q43 60 58 57 Q79 51 88 64 Q98 79 87 94 Q78 106 86 112 Q96 119 123 111 Q130 111 128 117 Q123 125 103 128 C77 133 60 123 62 103 L63 91Z','aqua')
    sh('M56 85 Q65 86 73 83 Q76 90 73 97 Q66 116 81 123 Q63 119 62 109 Q60 102 61 92Z','pale')
    sh('M35 70 C35 61 48 52 63 53 Q82 50 88 61 Q93 75 79 83 Q62 93 43 85 Q31 81 35 70Z','aqua')
    eye(45,69,.82);eye(68,66,1.04);ln('M38 79 Q47 84 56 80','#4a6e64',1.1)
    ln('M36 80 Q28 82 24 80 l-4 -2 m4 2 l-3 3','#bd6d73',1.25)
    for x,y in [(78,57),(86,77),(82,92),(83,110),(93,114),(104,114),(110,127),(121,124),(57,128)]:sh(f'M{x-3.4} {y} q3 -4 6.4 -.5 q-2.4 4 -6.4 .5Z','pale')
    seam('M67 98 l3.7 1.2 m-4 4 l3.7 1.2 m-3 4 l3 1.2')
def horse():
    sh('M124 76 Q141 74 147 88 Q150 97 144 111 Q141 117 144 120 Q136 121 133 116 Q129 108 132 99 Q138 88 125 87Z','mane')
    legs('clay','cocoa',132,5);nearlegs('clay','cocoa',136);body('clay')
    sh('M62 49 Q76 40 88 54 Q98 69 95 77 L99 79 Q96 92 88 94 Q74 92 68 83Z','mane')
    sh('M47 59 Q37 46 41 34 Q47 33 54 53Z','clay');sh('M58 55 Q57 40 67 30 Q72 36 66 53Z','clay')
    sh('M53 47 Q68 44 78 56 Q84 66 81 82 Q82 91 88 97 L66 108 Q55 100 52 85 Q49 79 46 83 L41 86 Q32 91 26 85 Q18 81 22 74 Q27 65 37 57 Q43 50 53 47Z','clay')
    sh('M47 55 Q52 50 56 52 Q54 62 46 69 L38 76 L32 74 Q42 64 47 55Z','cream')
    sh('M27 71 Q33 71 41 77 Q43 84 39 87 Q31 93 22 85 Q16 81 22 76Z','wheat')
    sh('M45 52 Q50 44 62 44 Q73 42 79 50 Q70 49 66 54 Q60 60 54 59 Q57 55 57 53 Q50 57 45 57Z','mane')
    eye(50,64,.9);ell(26,78,2,1.3,'cocoa',-33);ln('M23 84 Q29 88 36 84','#926c5e',.95)
    ln('M85 58 Q93 67 89 79','#d89a6e',1.15,opacity=.8);seam('M100 85 Q122 80 129 95')
def goat():
    legs('wheat','cocoa',130,8);nearlegs('wheat','cocoa',136)
    # Continuous scalloped fleece and curls instead of isolated bubbles.
    sh('M53 95 Q52 81 65 78 Q69 70 81 72 Q90 64 101 70 Q112 65 120 73 Q135 70 139 85 Q150 92 143 104 Q148 117 135 122 Q131 133 117 129 Q108 135 98 130 Q87 136 75 129 Q61 131 59 121 Q47 120 49 108 Q44 101 53 95Z','cream')
    sh('M39 67 C26 62 28 46 40 43 C53 38 60 48 57 56 Q54 63 48 61 Q42 60 42 55 Q43 50 47 51 Q50 52 48 54 Q53 54 52 50 Q49 46 44 48 Q33 51 39 60Z','wheat')
    sh('M55 66 Q54 54 65 52 Q79 46 89 57 Q86 71 78 84 Q71 96 65 96 Q53 97 48 86 Q44 76 47 70Z','wheat')
    sh('M52 65 Q36 59 31 65 Q31 73 50 76Z','wheat');sh('M75 60 Q89 51 99 58 Q96 68 80 71Z','wheat')
    sh('M43 64 Q38 57 46 53 Q46 45 55 46 Q61 40 67 44 Q75 42 78 49 Q86 47 87 55 Q87 64 77 64 Q73 70 67 66 Q60 70 55 66 Q48 69 43 64Z','cream')
    sh('M70 58 C68 46 77 35 90 36 C106 36 109 56 98 63 C91 68 83 62 84 56 Q84 52 89 50 Q95 49 96 54 Q96 57 92 56 Q93 60 97 56 Q101 50 94 45 C83 40 76 50 77 60Z','wheat')
    eye(51,73,.74);eye(68,74,.92);sh('M48 84 Q52 82 57 84 L54 88 Q51 88 48 84Z','cocoa');ln('M54 88 q2 4 6 3','#8a675a',.8)
    sh('M57 93 Q60 100 64 103 L65 98 L68 101 Q68 95 67 93Z','cream')
    for x,y in [(91,85),(111,77),(125,94),(103,112),(84,114)]:ln(f'M{x} {y} q-5 -2 -7 1 q-2 4 3 5','#bfa98c',1.1)
def monkey():
    ln('M112 110 C144 125 157 91 147 76 C141 66 130 71 132 79 Q133 86 139 83','clay',6.5)
    sh('M70 91 Q81 80 98 85 C116 88 127 102 119 116 Q114 125 101 127 L82 124 Q65 124 62 109Z','clay')
    ell(83,108,12,18,'wheat',-18);paw(105,132,'wheat');sh('M112 111 Q120 122 111 128 L103 131 Q98 136 92 131 Q92 126 98 124 L102 118Z','clay')
    ell(42,66,11,12,'clay');ell(41,66,7,7,'peach');ell(92,66,12,13,'clay');ell(93,66,7.5,7.5,'peach')
    sh('M42 58 Q43 45 59 42 Q63 37 70 38 L67 42 Q86 39 93 56 Q100 76 88 90 Q76 103 54 96 Q34 90 37 72Z','clay')
    sh('M43 68 Q42 56 53 55 Q61 53 66 62 Q71 52 80 55 Q90 57 87 71 Q85 76 82 78 Q87 85 79 91 Q69 101 54 92 Q43 89 43 80 Q39 73 43 68Z','wheat')
    eye(51,69,.84);eye(74,67,.98);ell(58,79,1.2,1,'cocoa');ell(63,78.8,1.3,1,'cocoa');ln('M53 84 Q62 92 72 83','#8b6150',1.1)
    sh('M74 99 Q72 113 65 122 L61 126 Q59 131 65 132 Q73 132 78 124 L85 107Z','clay');paw(64,132,'wheat')
    seam('M103 92 Q116 96 117 105')
def rooster():
    # Layered sickle feathers, comb, wattle, beak, clear three-toed feet.
    for d,c in [('M98 97 Q128 49 148 62 Q153 66 153 76 Q145 69 138 76 Q120 86 115 105Z','teal'),('M105 98 Q129 63 148 77 Q155 83 151 91 Q143 79 127 93 L115 110Z','aqua'),('M106 104 Q134 78 150 93 Q153 98 148 105 Q139 94 126 105 L112 116Z','teal')]:sh(d,c)
    for x in (76,97):
        ln(f'M{x} 113 q-1 9 -1 16 l-6 4 m6 -4 l6 3 m-6 -3 l-3 6','gold',3)
    sh('M55 65 Q64 60 72 68 Q79 78 81 80 Q95 83 105 81 Q123 78 132 73 Q130 93 125 104 Q115 127 92 127 Q69 129 57 117 Q46 106 49 89Z','clay')
    sh('M46 65 Q42 59 44 55 Q47 48 51 56 Q50 46 55 40 Q60 34 61 44 L61 51 Q64 42 68 42 Q74 43 67 56 Q74 51 77 55 Q78 62 67 67Z','red')
    sh('M47 69 Q52 59 65 61 Q73 60 77 73 Q79 85 91 91 L83 92 L88 99 Q76 98 69 92 L70 101 Q61 98 58 92 L55 99 Q47 92 48 85Z','gold')
    sh('M48 73 L32 79 Q32 81 37 82 L51 83Z','gold');ln('M35 80 L46 79','#ad792e',.75)
    sh('M48 81 Q53 88 49 94 Q45 98 43 91 Q40 94 39 89 Q39 84 45 80Z','red')
    eye(55,72,.91);sh('M84 93 Q100 84 119 88 Q113 108 93 113 Q82 115 77 106 Q72 99 84 93Z','fox')
    ln('M85 106 Q99 105 109 97 M90 109 Q104 105 112 98','#9c663f',1.1)
def dog():
    sh('M118 88 Q139 84 137 70 Q135 65 139 65 Q148 67 146 80 Q145 93 129 99Z','wheat')
    legs('wheat','wheat',132);body('wheat');nearlegs('wheat','cream',135)
    sh('M41 58 Q37 46 41 38 Q47 32 58 54Z','cocoa');sh('M42 57 Q45 42 47 42 L54 56Z','ear')
    sh('M47 56 Q59 47 76 53 Q89 59 89 74 Q90 90 76 99 Q65 108 48 103 Q37 101 32 90 Q24 88 25 80 Q28 75 39 75Z','wheat')
    sh('M75 54 Q86 49 92 57 Q100 67 91 83 Q87 89 82 84 Q75 76 73 64Z','cocoa')
    sh('M48 66 Q57 55 66 64 Q73 70 68 78 Q63 84 58 81 Q48 79 48 66Z','clay')
    sh('M27 78 Q38 75 49 83 Q55 87 66 86 Q67 95 55 99 Q41 102 33 93 Q25 91 25 84Z','cream')
    eye(43,72,.78);eye(60,71,.92);sh('M25 79 Q30 75 36 78 Q39 82 32 86 Q28 87 25 83Z','black')
    ln('M32 87 Q35 95 43 91','#7f665b',1.05);cheek(48,88,.75)
    sh('M75 97 Q84 95 87 89 L89 94 Q84 102 76 103Z','teal');ell(81,102,2.6,3,'gold')
def pig():
    ln('M125 90 C139 96 149 85 143 79 Q138 74 136 81 Q135 87 143 86 Q148 85 150 80','#c37a8a',2.75)
    legs('rose','clay',131,6);nearlegs('pink','clay',136);body('pink')
    sh('M40 66 Q32 57 34 46 Q34 41 40 43 Q52 47 58 59Z','pink')
    sh('M38 51 Q44 54 48 61 L40 64Z','rose')
    sh('M42 65 Q47 52 65 52 Q83 52 92 66 Q101 86 86 101 Q78 111 58 109 Q40 108 31 96 Q26 85 32 76Z','pink')
    sh('M68 59 Q73 42 77 39 Q82 36 85 43 Q92 58 85 70 Q81 72 76 66 L78 53 Q72 58 70 64Z','pink')
    eye(46,74,.8);eye(70,74,1);ell(42,88,13,9,'rose',-9)
    ell(36,88,2.1,3,'cocoa',-8);ell(45,87,2.3,3,'cocoa',-8)
    ln('M52 97 Q61 101 66 95','#a56b73',1.1);cheek(73,88);seam('M99 82 Q119 77 130 91')
def penguin():
    ell(93,130,12,4.4,'gold',1);ell(66,132,12,4.8,'gold',-6)
    sh('M44 75 Q43 56 54 46 Q64 37 77 37 Q96 36 106 53 Q115 68 114 88 Q115 99 127 109 Q125 112 115 110 Q117 123 105 129 Q88 138 65 128 Q50 120 47 107 Q42 100 42 88Z','teal')
    sh('M48 78 Q47 64 55 59 Q63 53 68 66 Q71 70 77 59 Q83 52 89 61 Q95 70 90 83 Q88 88 93 96 Q103 112 95 125 Q87 135 69 128 Q53 124 47 111 Q42 99 44 89Z','snow')
    sh('M47 80 Q51 76 62 78 Q67 79 66 82 Q60 88 47 86 Q39 84 39 82Z','gold')
    eye(52,71,.74);eye(77,70,1);cheek(79,82,.8)
    sh('M97 82 Q105 81 112 92 Q118 103 121 111 Q115 115 108 109 Q99 102 94 92 Q91 85 97 82Z','teal')
    seam('M101 88 Q111 97 115 106');stitch('M76 119 Q83 123 89 120',True)
def otter():
    # Upright river otter: broad low face, tiny lateral ears, long tapered
    # swimmer's tail and two short webbed paws that meet on the chest.
    sh('M95 108 Q109 107 121 115 C136 123 149 122 158 115 Q164 110 165 113 C161 123 148 130 137 132 C123 136 104 131 94 124Z','cocoa')
    sh('M56 88 C66 77 78 77 88 82 C103 89 111 105 122 115 Q128 123 120 129 Q113 136 101 132 Q84 137 69 129 Q55 123 53 108Z','cocoa')
    sh('M59 92 Q72 84 86 98 Q99 111 96 127 Q89 132 76 126 Q62 120 58 107Z','wheat')
    paw(109,131,'cocoa',-9);paw(76,133,'cocoa',-11)
    ell(39.7,72.7,5,4.5,'cocoa',-17);ell(39.5,72.3,2.6,2.5,'wheat')
    sh('M38 75 C42 64 58 59 70 60 Q84 59 92 66 Q101 76 93 85 Q87 95 70 97 Q53 100 40 93 Q32 88 38 75Z','cocoa')
    ell(88,70.6,5.1,5.6,'cocoa',28);ell(88,70.3,2.9,3.1,'wheat',28)
    sh('M36 83 Q39 78 48 79 Q50 77 54 78 Q62 75 70 78 Q77 79 77 85 Q75 91 63 93 Q52 95 48 91 Q40 94 35 88 Q33 86 36 83Z','cream')
    eye(44.8,75.4,.77);eye(67,73.7,.9)
    sh('M42 81 Q46 77.9 52 79.3 Q55 80 54.3 82.2 Q52.2 84.4 48.2 85.2 Q45.4 85.2 42.3 83.3 Q41.3 82.1 42 81Z','black')
    ln('M48 85 Q48 88 42 88 M48 85 Q52 89 57 86.8','#806450',.82)
    ln('M42 85.1 Q34 81.3 27 82.4 M43 87.6 Q32 85.9 25.5 88.1 M61.5 84.4 Q70 80 77 80.6 M63 87.1 Q73 85.2 80 87.3','#6f5145',.75)
    for x,y in [(38,84),(41,83.5),(62,83),(65,84.5)]:ell(x,y,.62,.48,'cocoa')
    sh('M59 99 Q65 97 67 101.5 L74 104 Q76 105 74 108 L72 108.2 L71 110 L68 110 Q64 112 61 108 Q58 105 59 99Z','cocoa')
    sh('M89 98 Q95 98 94 104 Q92 109 85 111.2 L79.3 112 Q76 111 77 109 L75.2 108 Q74.9 106 77.2 105.3 L76.8 104 Q77 102.2 80 103 L84 103 Q85 98.5 89 98Z','cocoa')
    ln('M70.3 106.1 l2.3 .6 m-3.6 1.5 2.2 .6 M78.8 105.6 l3.1 .2 m-3.4 2 3 .2','#c09471',.58)
    ln('M70 120 Q78 125 85 123','#c19a71',.8)
def svg_for(name):
    global P
    P=[]
    globals()[name.lower()]()
    defs=''.join(f'<radialGradient id="{n}" cx="34%" cy="22%" r="85%"><stop stop-color="#{hi}"/><stop offset=".56" stop-color="#{mid}"/><stop offset="1" stop-color="#{lo}"/></radialGradient>' for n,(lo,mid,hi) in PALETTE.items())
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="180" height="160" viewBox="0 0 180 160"><defs>{defs}</defs>'+''.join(P)+'</svg>'

def texture(im,seed):
    # Short, directional fibres with correlated nap and a fine textile tooth;
    # micro-displacement is applied to pigment and alpha *together*, preventing halos.
    a=np.array(im).astype(np.int16)
    rng=np.random.default_rng(seed)
    h,w=a.shape[:2]; y,x=np.mgrid[0:h,0:w]
    def field():
        u=Image.fromarray(rng.integers(0,256,(h//3,w//3),dtype=np.uint8))
        return np.asarray(u.resize((w,h),Image.Resampling.BICUBIC)).astype(float)/128-1
    n=field();m=field()
    dx=np.round(n*1.35+.30*rng.normal(size=n.shape)).astype(int)
    dy=np.round(m*1.35+.30*rng.normal(size=n.shape)).astype(int)
    a=a[np.clip(y+dy,0,h-1),np.clip(x+dx,0,w-1)]
    # Coherent tufts change orientation instead of applying uniform speckle.
    theta=.7+.32*np.sin(x/42)+.42*np.cos(y/47)
    nx=np.round(np.cos(theta)*1.4).astype(int);ny=np.round(np.sin(theta)*1.4).astype(int)
    fleck=rng.normal(0,1,(h,w))
    hair=.42*fleck+.32*fleck[np.clip(y-ny,0,h-1),np.clip(x-nx,0,w-1)]+.26*fleck[np.clip(y-2*ny,0,h-1),np.clip(x-2*nx,0,w-1)]
    grain=np.rint(.8*n+8.7*hair).astype(int)
    a[:,:,:3]=np.clip(a[:,:,:3]+grain[:,:,None],0,255)
    # Remove RGB from fully transparent pixels.
    a[a[:,:,3]==0]=0
    return Image.fromarray(a.astype(np.uint8))
def render(name,where):
    with tempfile.TemporaryDirectory() as d:
        src=Path(d)/'art.svg';out=Path(d)/'r.png'
        src.write_text(svg_for(name))
        subprocess.run(['inkscape',str(src),'--export-width=900','--export-filename='+str(out)],check=True,stdout=subprocess.DEVNULL,stderr=subprocess.PIPE)
        r=Image.open(out).convert('RGBA');r=r.crop(r.getchannel('A').getbbox())
        # Lock body footline without stretching anatomy; max width 334 height 312.
        # Species silhouettes retain relative proportions and natural negative space.
        ratio=min(332/r.width,308/r.height);r=r.resize((round(r.width*ratio),round(r.height*ratio)),Image.Resampling.LANCZOS)
        im=Image.new('RGBA',(384,384));im.paste(r,((384-r.width)//2,349-r.height))
        im=texture(im,7100+SPECS.index(name));im.save(where/(name+'.png'),optimize=True)
        size=(where/(name+'.png')).stat().st_size
        assert size<=262144, (name,size)
        return (name,size,im.getchannel('A').getbbox())
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--out',type=Path,default=Path('Plush'));p.add_argument('animals',nargs='*')
    args=p.parse_args();args.out.mkdir(parents=True,exist_ok=True)
    for v in (args.animals or SPECS):
        if v not in SPECS:p.error('unknown species')
        print(*render(v,args.out),flush=True)
