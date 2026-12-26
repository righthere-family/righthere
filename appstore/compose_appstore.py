# App Store screenshots: brand arc + soft color blobs behind the device,
# two-tone headline in New York, the system serif the app itself is set in,
# Helvetica Neue subline. 1284x2778 (the size App Store Connect accepts for
# the 6.5"/6.9" slot).
# Raw device shots live in raw/, output lands next to this script.
#
# The raw shots come from throwaway families: stage.sql creates them and
# unstage.sql removes them again. Launch the app into one of them with
#   -createdFamilyToken <app token> -appLanguage ru|en -appTheme light -onboardingDone 1
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import os

BASE = os.path.dirname(os.path.abspath(__file__))
SERIF = '/System/Library/Fonts/NewYork.ttf'
NEUE = '/System/Library/Fonts/HelveticaNeue.ttc'

W, H = 1284, 2778
BG = (245, 240, 231)
INK = (51, 41, 31)
SUB = (122, 111, 98)
HONEY = (184, 121, 26)
CHERRY = (142, 58, 76)

HEAD_SIZE = 86
f_sub = ImageFont.truetype(NEUE, 45, index=0)

# The file is a variable font: optical size, weight, grade. Left alone it
# takes the cut meant for poster sizes, all hairlines. The canvas is three
# pixels to the point, so the optical size follows the size in points, the
# way the app's own headings get it.
def serif(size):
    font = ImageFont.truetype(SERIF, size)
    font.set_variation_by_axes([size / 3, 600, 0])
    return font

def bez(t, p0, p1, p2):
    return ((1-t)**2*p0[0] + 2*(1-t)*t*p1[0] + t**2*p2[0],
            (1-t)**2*p0[1] + 2*(1-t)*t*p1[1] + t**2*p2[1])

def rounded_mask(size, radius):
    m = Image.new('L', size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size[0]-1, size[1]-1], radius=radius, fill=255)
    return m

def compose(src, dst, head_lines, subline, shot_top=545, shot_w=1148):
    canvas = Image.new('RGB', (W, H), BG)

    blobs = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    bd = ImageDraw.Draw(blobs)
    bd.ellipse([W-620, 240, W+240, 1100], fill=(184, 121, 26, 56))
    bd.ellipse([-300, 1900, 460, 2660], fill=(142, 58, 76, 40))
    bd.ellipse([-260, 120, 360, 740], fill=(63, 122, 78, 30))
    blobs = blobs.filter(ImageFilter.GaussianBlur(160))
    canvas = Image.alpha_composite(canvas.convert('RGBA'), blobs)

    arc = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    ad = ImageDraw.Draw(arc)
    p0, p1, p2 = (40, 1500), (W//2, 300), (W-40, 1500)
    for i in range(1, 30):
        t = i / 30
        x, y = bez(t, p0, p1, p2)
        ad.ellipse([x-11, y-11, x+11, y+11], fill=(184, 121, 26, 96))
    canvas = Image.alpha_composite(canvas, arc)
    draw = ImageDraw.Draw(canvas)

    # Both lines share one size: the widest of them decides it.
    size, f_head = HEAD_SIZE, serif(HEAD_SIZE)
    def width(segments):
        return sum(draw.textlength(t, font=f_head) for t, _ in segments)
    while max(width(line) for line in head_lines) > W - 120 and size > 60:
        size -= 2
        f_head = serif(size)

    y = 158
    for segments in head_lines:
        x = (W - width(segments)) / 2
        for t, color in segments:
            draw.text((x, y), t, font=f_head, fill=color)
            x += draw.textlength(t, font=f_head)
        y += 112

    # A long subline shrinks to fit instead of running off both edges.
    sub_font, size = f_sub, 45
    while draw.textlength(subline, font=sub_font) > W - 140 and size > 30:
        size -= 1
        sub_font = ImageFont.truetype(NEUE, size, index=0)
    sw = draw.textlength(subline, font=sub_font)
    draw.text(((W - sw) / 2, y + 26 + (45 - size) / 2), subline, font=sub_font, fill=SUB)

    shot = Image.open(os.path.join(BASE, 'raw', src)).convert('RGB')
    th = round(shot.height * shot_w / shot.width)
    shot = shot.resize((shot_w, th), Image.LANCZOS)
    radius = 78
    sx = (W - shot_w) // 2
    shadow = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        [sx - 6, shot_top + 20, sx + shot_w + 6, shot_top + th],
        radius=radius, fill=(51, 41, 31, 74))
    shadow = shadow.filter(ImageFilter.GaussianBlur(40))
    canvas = Image.alpha_composite(canvas, shadow)
    canvas.paste(shot, (sx, shot_top), rounded_mask((shot_w, th), radius))

    canvas.convert('RGB').save(os.path.join(BASE, dst), optimize=True)
    print(dst)

compose('shot-today.png', 'appstore-1.png',
        [[('Она нажала кнопку.', INK)], [('Ты ', INK), ('выдыхаешь', HONEY), ('.', INK)]],
        'Каждое утро мама отвечает одной кнопкой в Telegram')

compose('shot-widget.png', 'appstore-2.png',
        [[('Всё хорошо —', INK)], [('видно ', INK), ('с первого взгляда', HONEY)]],
        'Виджеты на экране «Домой»: вся семья или кто-то один')

compose('shot-history.png', 'appstore-3.png',
        [[('Спокойные дни', INK)], [('складываются в ', INK), ('месяцы', HONEY)]],
        'Весь месяц заботы — на одном экране')

compose('shot-day.png', 'appstore-4.png',
        [[('Не догадки —', INK)], [('её слова', CHERRY)]],
        'Ты видишь её сообщение — а не тишину')

compose('shot-messages.png', 'appstore-5.png',
        [[('Она пишет —', INK)], [('ты ', INK), ('отвечаешь', HONEY)]],
        'Ответ придёт ей в Telegram — прямо к её сообщению')

compose('shot-postcard.png', 'appstore-6.png',
        [[('Пара ', INK), ('тёплых слов', HONEY), (' —', INK)], [('прямо ей в Telegram', INK)]],
        'Ты пишешь в приложении — мама получает открытку от бота')

compose('shot-two.png', 'appstore-7.png',
        [[('Мама и папа —', INK)], [('на ', INK), ('одном', HONEY), (' экране', INK)]],
        'У каждого — своё утро и свой часовой пояс')

# ── English series ───────────────────────────────────────────────────────────

compose('shot-today-en.png', 'appstore-en-1.png',
        [[('She taps a button.', INK)], [('You ', INK), ('breathe out', HONEY), ('.', INK)]],
        'Every morning mom answers with one button in Telegram')

compose('shot-widget-en.png', 'appstore-en-2.png',
        [[('All good —', INK)], [('at a ', INK), ('single glance', HONEY)]],
        'Home Screen widgets: the whole family or just one parent')

compose('shot-history-en.png', 'appstore-en-3.png',
        [[('Calm days', INK)], [('add up to ', INK), ('months', HONEY)]],
        'A whole month of care on one screen')

compose('shot-day-en.png', 'appstore-en-4.png',
        [[('Not guesses —', INK)], [('her own words', CHERRY)]],
        'You see her message — not silence')

compose('shot-messages-en.png', 'appstore-en-5.png',
        [[('She writes —', INK)], [('you ', INK), ('reply', HONEY)]],
        'Your reply lands in her Telegram, right under her message')

compose('shot-postcard-en.png', 'appstore-en-6.png',
        [[('A few ', INK), ('warm words', HONEY), (' —', INK)], [('straight to her Telegram', INK)]],
        'You write in the app — mom gets a postcard from the bot')

compose('shot-two-en.png', 'appstore-en-7.png',
        [[('Mom and dad —', INK)], [('on ', INK), ('one', HONEY), (' screen', INK)]],
        'Each with their own morning and their own time zone')
