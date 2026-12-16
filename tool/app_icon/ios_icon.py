# iOS 앱 아이콘(ios/Runner/AppIcon.icon)을 만든다. 기호형 E2 라: 달력 + 숟가락 든 앱 불꽃이.
# 얼굴·숟가락 수치는 flame_face.py(Android와 공용)에 있다.
# iOS 26부터 PNG 아이콘에는 시스템이 유리 효과(테두리·반사·그림자)를 강제로 입혀서,
# Icon Composer 문서로 만들고 층마다 유리 효과를 끈다. 층마다 1024 캔버스 SVG라 위치 계산이 필요 없다.
# 사용법(저장소 루트에서): python3 tool/app_icon/ios_icon.py ios/Runner/AppIcon.icon [<평면 미리보기.svg>]
#   두 번째 인자를 주면 층을 모두 겹친 평면 SVG도 쓴다(assets/app_icon_1024.png·Android 레거시 PNG 원본).
# 미리보기: "/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool" \
#   ios/Runner/AppIcon.icon --export-image --output-file out.png --platform iOS --rendition Default \
#   --width 1024 --height 1024 --scale 1
import json, sys, os
from flame_face import EYES, EYE_R, SMILE, SMILE_W, SPOON
out = sys.argv[1]
FLAME_D = 'M512 800 C392 800 300 722 300 616 C300 544 334 496 384 456 C388 500 408 526 440 536 C436 452 474 372 560 300 C556 372 604 416 660 468 C702 508 724 556 724 616 C724 722 632 800 512 800 Z'
BG, RING, CORAL, ORANGE, INK = '#F5F7FB', '#8E7CFF', '#FF6B81', '#FFA93A', '#2A2550'
COLORS = {'ink': INK, 'white': '#FFFFFF', 'orange': ORANGE}

def svg(body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">{body}</svg>\n'

def num(v):
    return f'{v:.2f}'.rstrip('0').rstrip('.')

# 몸통·눈·입은 불꽃 좌표라 같은 변환 아래에, 숟가락·손은 캔버스 좌표 그대로 그린다
g = 'transform="translate(512 652) scale(1.04) translate(-512 -550)"'
(sx, sy), (cx, cy), (ex, ey) = SMILE
layers = {
    'band.svg':  f'<rect width="1024" height="236" fill="{CORAL}"/>',
    'rings.svg': ''.join(f'<rect x="{x-38}" y="120" width="76" height="176" rx="38" fill="{RING}"/>' for x in (330, 694)),
    'flame.svg': f'<g {g}><path d="{FLAME_D}" fill="{ORANGE}"/></g>',
    'face.svg':  (f'<g {g}>'
                  + ''.join(f'<circle cx="{num(x)}" cy="{num(y)}" r="{num(EYE_R)}" fill="{INK}"/>' for x, y in EYES)
                  + f'<path d="M{num(sx)} {num(sy)} Q{num(cx)} {num(cy)} {num(ex)} {num(ey)}" fill="none" '
                    f'stroke="{INK}" stroke-width="{num(SMILE_W)}" stroke-linecap="round"/></g>'
                  + ''.join(f'<path d="{d}" fill="{COLORS[c]}"/>' for c, d in SPOON)),
}
os.makedirs(f'{out}/Assets', exist_ok=True)
for name, body in layers.items():
    open(f'{out}/Assets/{name}', 'w').write(svg(body))
if len(sys.argv) > 2:
    # 뒤 층부터: 바탕 → 띠 → 고리 → 몸통 → 얼굴
    flat = f'<rect width="1024" height="1024" fill="{BG}"/>' + ''.join(layers[n] for n in ('band.svg', 'rings.svg', 'flame.svg', 'face.svg'))
    open(sys.argv[2], 'w').write(svg(flat))

def layer(name):
    return {'glass': False, 'image-name': f'{name}.svg', 'name': name,
            'position': {'scale': 1, 'translation-in-points': [0, 0]}}

def group(names):
    # 평평하게: 유리·반사·그림자·투명도·흐림 모두 끈다
    return {'blur-material': None, 'layers': [layer(n) for n in names],
            'shadow': {'kind': 'none', 'opacity': 0.5},
            'specular': False,
            'translucency': {'enabled': False, 'value': 0.5}}

def srgb(h):
    r, g, b = (int(h[i:i+2], 16) / 255 for i in (1, 3, 5))
    return f'srgb:{r:.5f},{g:.5f},{b:.5f},1.00000'

doc = {
    'fill': {'solid': srgb(BG)},
    # 앞 그룹이 배열 앞쪽. 불꽃(얼굴 위) → 달력
    'groups': [group(['face', 'flame']), group(['rings', 'band'])],
    'supported-platforms': {'squares': ['iOS']},
}
json.dump(doc, open(f'{out}/icon.json', 'w'), indent=2)
print(open(f'{out}/icon.json').read())
