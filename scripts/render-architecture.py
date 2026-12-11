#!/usr/bin/env python3
"""Render the fixed-grid SmartWay architecture using official AWS vector icons.

Run: python3 scripts/render-architecture.py
Icons: AWS Architecture Icons, https://aws.amazon.com/architecture/icons/
Copyright Amazon Web Services, Inc.
Requires Pillow, system Noto Sans, librsvg and Cairo. No network access.
"""
from pathlib import Path
from html import escape
import ctypes as C
from xml.etree import ElementTree as ET
from PIL import ImageFont

ROOT = Path(__file__).resolve().parents[1] / 'docs' / 'images'
W, H = 1920, 1550
INK, MUTED, LINE = '#172b46', '#52657d', '#d7e0eb'
DEV, PROD = '#157b70', '#ad6b13'
FONT = '/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf'
BOLD = '/usr/share/fonts/truetype/noto/NotoSans-SemiBold.ttf'
if not Path(BOLD).exists():
    BOLD = '/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf'
parts = []
checks = []


def rect(x, y, w, h, fill='white', stroke=LINE, r=10, dash=None):
    attrs = f' stroke-dasharray="{dash}"' if dash else ''
    parts.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}" stroke="{stroke}" stroke-width="1.3"{attrs}/>')


def text(x, y, value, size=16, color=INK, weight=400, limit=None, anchor='start'):
    if limit is not None:
        actual = ImageFont.truetype(BOLD if weight >= 600 else FONT, size).getlength(value)
        checks.append((value, actual, limit))
        assert actual <= limit, (value, actual, limit)
    parts.append(f'<text x="{x}" y="{y}" font-size="{size}" fill="{color}" font-weight="{weight}" text-anchor="{anchor}">{escape(value)}</text>')


def path(points, color='#60758e', dash=False, arrow=True, width=2):
    d = 'M ' + ' L '.join(f'{x} {y}' for x, y in points)
    attrs = ' stroke-dasharray="7 6"' if dash else ''
    if arrow:
        key = {'#60758e': 'neutral', DEV: 'dev', PROD: 'prod', '#7c69a6': 'front'}[color]
        attrs += f' marker-end="url(#{key})"'
    parts.append(f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{width}" stroke-linejoin="round"{attrs}/>')


def icon(name, x, y, size=48):
    parts.append(f'<use xlink:href="#icon-{name}" x="{x}" y="{y}" width="{size}" height="{size}"/>')


def card(x, y, w, h, name, title, lines, title_size=19, size=16, fill='white'):
    rect(x, y, w, h, fill=fill)
    isize = 48 if w >= 400 else 38
    icon(name, x + 18, y + (h-isize)/2, isize)
    tx = x + 18 + isize + 16
    text(tx, y + 30, title, title_size, weight=600, limit=w-(tx-x)-16)
    for i, line in enumerate(lines):
        text(tx, y + 54 + 21*i, line, size, MUTED, limit=w-(tx-x)-16)


parts.append(f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{W}" height="{H}" viewBox="0 0 {W} {H}" role="img" aria-labelledby="title desc">')
parts.append('<title id="title">SmartWay — arquitetura AWS e entrega do aplicativo Android</title>')
parts.append('<desc id="desc">Pipeline do front-end entrega APK assinado. APKs da main usam produção e APKs da develop usam desenvolvimento. Os deploys do backend são automáticos por branch. Cada ambiente tem ALB, ECS Fargate, RDS, ECR, Secrets Manager e CloudWatch próprios. Rede e endpoints privados são compartilhados.</desc>')
parts.append('<defs>')
for name, color in [('neutral', '#60758e'), ('dev', DEV), ('prod', PROD), ('front', '#7c69a6')]:
    parts.append(f'<marker id="{name}" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M 0 1 L 9 5 L 0 9 Z" fill="{color}"/></marker>')
for file in sorted((ROOT/'aws-icons').glob('*.svg')):
    root = ET.fromstring(file.read_text())
    for el in root.iter():
        el.attrib.pop('id', None)
    content = ''.join(ET.tostring(el, encoding='unicode') for el in root if not el.tag.endswith('title'))
    viewbox = root.attrib.get('viewBox', '0 0 80 80')
    parts.append(f'<symbol id="icon-{file.stem}" viewBox="{viewbox}">{content}</symbol>')
parts.append('</defs>')
parts.append('<g font-family="Noto Sans, sans-serif">')
rect(0, 0, W, H, '#f7f9fc', 'none', 0)

# Header. The diagram has one baseline grid and mirrored environment columns.
text(64, 67, 'SmartWay', 38, weight=600)
text(64, 100, 'Arquitetura AWS e entrega do aplicativo', 21, MUTED)
text(1856, 66, 'DEVELOP  /  PRODUCTION', 15, MUTED, weight=600, anchor='end')
text(1856, 96, 'APKs e deploys por branch', 15, MUTED, anchor='end')

# Front-end distribution: fixed horizontal flow, separate from backend deploys.
rect(64, 132, 1792, 158, '#f0edf8', '#ded7ed', 12)
text(88, 163, '01  /  ENTREGA DO FRONT-END', 15, '#65518b', weight=600)
text(1832, 163, 'Flutter Android · APKs validados por ambiente', 14, MUTED, anchor='end')
steps = [
    (88, 300, '01', 'Código no GitHub', ['Push develop / main / feat/**', 'Tag vX.Y.Z ou execução manual']),
    (444, 376, '02', 'GitHub Actions', ['Análise + testes → build Android', 'APK assinado e versionado']),
    (876, 400, '03', 'Distribuição do APK', ['Actions Artifacts · 30 dias', 'Tags: também GitHub Releases']),
    (1332, 500, '04', 'App instalado no Android', ['Download do APK + instalação no celular', 'main: produção · develop: desenvolvimento']),
]
for x, w, num, title, lines in steps:
    rect(x, 186, w, 82, 'white', '#ded7ed', 8)
    text(x+16, 215, num, 15, '#7c69a6', weight=600)
    text(x+48, 214, title, 18, weight=600, limit=w-64)
    for j, value in enumerate(lines):
        text(x+48, 237+19*j, value, 14, MUTED, limit=w-64)
for a, b in [(388,444), (820,876), (1276,1332)]:
    path([(a,227),(b-8,227)], '#7c69a6')

# Orthogonal app ingress. DNS and certificate cards are configuration context.
path([(1582,268),(1582,316),(960,316),(960,490)], width=2.4)
card(64, 350, 824, 82, 'route53', 'Amazon Route 53', ['DNS: cada domínio resolve para o ALB do seu ambiente'], title_size=19)
card(1032, 350, 824, 82, 'acm', 'AWS Certificate Manager', ['Certificado TLS compartilhado · HTTPS nos dois ALBs'], title_size=19)
path([(888,391),(946,391)], dash=True, arrow=False, width=1.5)
path([(1032,391),(974,391)], dash=True, arrow=False, width=1.5)
text(64, 471, '02  /  AWS · us-east-1', 17, weight=600)
text(1856, 471, '1 VPC compartilhada · 2 zonas de disponibilidade · isolamento por security groups', 15, MUTED, anchor='end')

# Identical coordinates for the two environment lanes.
for x, name, color, tint, border, domain, db in [
    (64, 'DEVELOP', DEV, '#f0f8f6', '#b6d8cf', 'smartway-develop.devopsenac.com/api', 'Banco develop'),
    (984, 'PRODUCTION', PROD, '#fdf7ed', '#e6cfaa', 'smartway.devopsenac.com/api', 'Banco production'),
]:
    rect(x, 516, 872, 584, tint, border, 12)
    text(x+28, 553, name, 23, color, weight=600)
    text(x+28, 575, 'Ativo · recursos próprios', 14, MUTED)
    text(x+560, 553, 'SERVIÇOS GERENCIADOS', 13, MUTED, weight=600)
    # Narrow subnet boundaries accurately exclude managed regional services.
    rect(x+20, 584, 510, 128, '#ffffff', border, 7)
    text(x+36, 600, 'SUB-REDES PÚBLICAS', 11, MUTED, weight=600)
    rect(x+20, 752, 510, 328, '#ffffff', border, 7, '5 5')
    text(x+36, 770, 'SUB-REDES PRIVADAS · SEM IP PÚBLICO', 11, MUTED, weight=600)
    # Main runtime spine: all centers and arrows use the same x per lane.
    card(x+40, 612, 470, 88, 'alb', 'Application Load Balancer', [domain, 'HTTPS :443 · entrada pública'], title_size=19, size=14)
    card(x+40, 788, 470, 96, 'ecs', 'Amazon ECS + Fargate', ['API Spring Boot · 1 tarefa saudável', 'Container privado · porta 8080'], title_size=19, size=15)
    icon('fargate', x+470, 800, 24)
    card(x+40, 964, 470, 96, 'rds', 'Amazon RDS · PostgreSQL 17', [db+' · Single-AZ', 'Criptografia · backup de 7 dias'], title_size=18, size=15)
    mid = x+275
    path([(mid,700),(mid,788)], color, width=2.2)
    text(mid+16, 739, 'HTTP :8080', 14, color)
    path([(mid,884),(mid,964)], color, width=2.2)
    text(mid+16, 929, 'TLS :5432 · verify-full', 14, color)
    # Supporting services have a fixed width and their own connector gutter.
    card(x+560, 612, 272, 88, 'ecr', 'Amazon ECR', ['Imagens por digest'], title_size=17, size=14)
    card(x+560, 788, 272, 96, 'secrets', 'Secrets Manager', ['Credenciais do banco'], title_size=16, size=13)
    card(x+560, 964, 272, 96, 'cloudwatch', 'CloudWatch', ['Logs, métricas', 'e alarmes'], title_size=17, size=14)
    path([(x+560,656),(x+536,656),(x+536,812),(x+510,812)], dash=True, width=1.5)
    path([(x+560,836),(x+510,836)], dash=True, width=1.5)
    path([(x+510,860),(x+548,860),(x+548,990),(x+560,990)], dash=True, width=1.5)
    path([(x+510,1030),(x+560,1030)], dash=True, width=1.5)

# Draw ingress above the completed lane surfaces so its arrowheads stay visible.
path([(960,490),(339,490),(339,612)], DEV, width=2.2)
path([(960,490),(1259,490),(1259,612)], PROD, width=2.4)
parts.append('<circle cx="960" cy="490" r="4" fill="#60758e"/>')
# Ingress labels live in the empty lane-header gutter, never on a connector.
text(358, 549, 'HTTPS :443 · APK develop', 14, DEV, weight=600)
text(358, 573, 'API de desenvolvimento', 13, MUTED)
text(1278, 549, 'HTTPS :443', 14, PROD, weight=600)
text(1278, 573, 'API do APK main / release', 13, MUTED)

# Shared foundation: plain aligned cards, not a second topology.
card(64, 1130, 1128, 104, 'privatelink', 'Rede privada compartilhada', ['Endpoints: ECR API + ECR Docker + Logs + Secrets Manager; gateway S3.', '4 endpoints de interface em 2 AZs + 1 gateway · sem NAT Gateway.'], title_size=19, size=16, fill='#edf2f8')
card(1224, 1130, 632, 104, 's3', 'Amazon S3 · state do Terraform', ['States separados por ambiente e fundação.', 'Privado · criptografado · versionado · locking.'], title_size=19, size=15, fill='#edf2f8')

# Backend delivery stays below runtime so the application flow remains clean.
text(64, 1281, '03  /  DEPLOY DO BACKEND', 17, weight=600)
rect(64, 1304, 872, 106, '#f0f8f6', '#b6d8cf', 10)
icon('iam', 84, 1332, 48)
text(152, 1335, 'Develop · GitHub Actions + OIDC', 19, DEV, weight=600)
text(152, 1362, 'Push / merge em develop → testes + scan → ECR → ECS por digest.', 15, MUTED, limit=750)
text(152, 1387, 'Rollout automático · role exclusiva de desenvolvimento.', 15, MUTED, limit=750)
rect(984, 1304, 872, 106, '#fdf7ed', '#e6cfaa', 10)
icon('iam', 1004, 1332, 48)
text(1072, 1335, 'Production · GitHub Actions + OIDC', 19, PROD, weight=600)
text(1072, 1362, 'Push / merge na main → testes + scan → ECR → ECS por digest.', 15, MUTED, limit=750)
text(1072, 1387, 'Rollout automático · role exclusiva de produção.', 15, MUTED, limit=750)

# Compact legend and evidence; operating details stay in the architecture doc.
path([(64,1450),(104,1450)], DEV, arrow=True)
text(116, 1455, 'Fluxo principal', 14, MUTED)
path([(286,1450),(326,1450)], dash=True)
text(338, 1455, 'Configuração, apoio ou caminho opcional', 14, MUTED)
text(1856, 1455, 'MVP: 1 tarefa + RDS Single-AZ por ambiente', 14, MUTED, anchor='end')
text(64, 1490, 'APKs: main → produção · develop → desenvolvimento. Deploys AWS automáticos conforme a branch.', 13, MUTED)
text(64, 1516, 'Ícones oficiais AWS Architecture Icons · © Amazon Web Services, Inc. · aws.amazon.com/architecture/icons', 12, MUTED)
text(1856, 1516, 'SMARTWAY  /  ARQUITETURA', 12, MUTED, weight=600, anchor='end')
parts.append('</g></svg>')
svg = ROOT/'arquitetura-smartway.svg'
svg.write_text('\n'.join(parts)+'\n')
ET.parse(svg)

# Librsvg renders the exact SVG, including embedded official vector symbols.
rsvg = C.CDLL('librsvg-2.so.2')
cairo = C.CDLL('libcairo.so.2')
gobject = C.CDLL('libgobject-2.0.so.0')
rsvg.rsvg_handle_new_from_file.argtypes = [C.c_char_p, C.c_void_p]
rsvg.rsvg_handle_new_from_file.restype = C.c_void_p
rsvg.rsvg_handle_render_cairo.argtypes = [C.c_void_p, C.c_void_p]
rsvg.rsvg_handle_render_cairo.restype = C.c_int
cairo.cairo_image_surface_create.argtypes = [C.c_int, C.c_int, C.c_int]
cairo.cairo_image_surface_create.restype = C.c_void_p
cairo.cairo_create.argtypes = [C.c_void_p]
cairo.cairo_create.restype = C.c_void_p
cairo.cairo_scale.argtypes = [C.c_void_p, C.c_double, C.c_double]
cairo.cairo_surface_write_to_png.argtypes = [C.c_void_p, C.c_char_p]
cairo.cairo_surface_write_to_png.restype = C.c_int
cairo.cairo_destroy.argtypes = [C.c_void_p]
cairo.cairo_surface_destroy.argtypes = [C.c_void_p]
gobject.g_object_unref.argtypes = [C.c_void_p]
handle = rsvg.rsvg_handle_new_from_file(str(svg).encode(), None)
assert handle, 'Failed to load SVG'
scale = 2
surface = cairo.cairo_image_surface_create(0, W*scale, H*scale)
ctx = cairo.cairo_create(surface)
cairo.cairo_scale(ctx, scale, scale)
assert rsvg.rsvg_handle_render_cairo(handle, ctx), 'Failed to render SVG'
assert cairo.cairo_surface_write_to_png(surface, str(ROOT/'arquitetura-smartway.png').encode()) == 0
cairo.cairo_destroy(ctx)
cairo.cairo_surface_destroy(surface)
gobject.g_object_unref(handle)
print(f'Generated SVG + {W*scale}×{H*scale} PNG; {len(checks)} text-width checks passed.')
