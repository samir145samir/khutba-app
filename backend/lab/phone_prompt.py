"""How a translator on the phone is asked: Tencent's official prompts for
Hy-MT3, the khutbah word list and the sentences before. Used by ab_local.py.
Official prompts: https://huggingface.co/tencent/Hy-MT3-1.8B (table "Translation
Task Instruction Examples"). The model has no system prompt."""
import re
LANG = {'de': 'German', 'en': 'English'}
# One fixed word per term: the model copies the right side as it stands, so no
# "a / b", no brackets and no article ("des der Allerbarmer"). Left: how the term is written without its prefixes.
WORDS = {'ar': {
    'تقوى الله': 'Gottesfurcht', 'تقوى': 'Gottesfurcht', 'صبر': 'Geduld', 'سنة نبيه': 'Sunna Seines Propheten', 'سنة النبي': 'Sunna des Propheten',
    'أمة': 'Umma', 'دنيا': 'Diesseits', 'آخرة': 'Jenseits', 'فتنة': 'Prüfung', 'فتن': 'Prüfungen', 'خطبة': 'Freitagspredigt',
    'حسن الخلق': 'guter Charakter', 'مكارم الأخلاق': 'edle Charakterzüge', 'أخلاق': 'Charakter', 'غيبة': 'üble Nachrede', 'نميمة': 'Verleumdung',
    'لا شريك له': 'Er hat keinen Teilhaber', 'شرك': 'Beigesellung', 'توبة': 'Reue', 'دعاء': 'Bittgebet', 'ذكر الله': 'Gedenken an Allah', 'زكاة': 'Zakat',
    'صدقة': 'Almosen', 'رحمن': 'Allerbarmer', 'أما بعد': 'Nun denn', 'عباد الله': 'Diener Allahs', 'صلى الله عليه وسلم': 'Allahs Segen und Frieden auf ihm',
    'رضي الله عنهما': 'möge Allah mit beiden zufrieden sein', 'رضي الله عنها': 'möge Allah mit ihr zufrieden sein', 'رضي الله عنه': 'möge Allah mit ihm zufrieden sein',
    'عليه السلام': 'Friede sei mit ihm', 'رحمكم الله': 'möge Allah sich eurer erbarmen', 'سيدنا ونبينا محمد': 'unser Herr und Prophet Muhammad'},
    # Only for recognizers that know Turkish (Cohere does not). Endings may follow.
    'tr': {'takva': 'Gottesfurcht', 'sabır': 'Geduld', 'sabr': 'Geduld', 'peygamberimizin sünneti': 'Sunna unseres Propheten', 'ümmet': 'Umma', 'dünya hayatı': 'das diesseitige Leben',
           'ahiret': 'Jenseits', 'fitne': 'Zwietracht', 'hutbe': 'Freitagspredigt', 'cemaat': 'Gemeinde', 'gıybet': 'üble Nachrede', 'tövbe': 'Reue', 'dua': 'Bittgebet'}}
MARKS = re.compile('[\u064B-\u065F\u0670\u0640]')

def words(text, source='ar', most=8):
    """Terms of the word list that occur in the text, as written there."""
    text, found, taken = MARKS.sub('', text), [], []
    for term, out in sorted(WORDS[source].items(), key=lambda w: -len(w[0])):
        # Before a term only "and, so, with, for, like" and the article; "و"+"صبر"
        # counts, a longer word that merely contains the letters does not.
        rx = rf'(?<!\w)(?:[وف]?(?:[بك]?ال|لل|[بلك])?|[وف])({term})(?!\w)' if source == 'ar' else rf'(?<!\w)({term}\w*)'
        for m in re.finditer(rx, text, re.I):
            if any(m.start() < b and a < m.end() for a, b in taken): continue
            taken.append(m.span())
            if (m.group(0), out) not in found: found.append((m.group(0), out))
    return found[:most]

def hy_mt3(text, target='de', source='ar', before=(), glossary=True):
    """before: the last one or two (original, translation) pairs, context only.
    Measured on 25 Dec 2026 (46 passages): leaving the translation empty is as
    good, and both ways the model sometimes repeats the context as if it were new."""
    g = words(text, source) if glossary and target == 'de' else []
    p = ('Reference the following translations:\n' + '\n'.join(f'{a} translates to {b}' for a, b in g) + '\n\n') if g else ''
    if before:
        bg = '\n'.join(f'{a}\n{b}'.strip() for a, b in before[-2:])
        p = f'[Background Information]\n{bg}\n\n{p}'
        p += f'Please translate the following text into {LANG[target]}, taking the provided background information into consideration.\n\n[Source Text]\n{text}'
    else:
        p += f'Translate the following text into {LANG[target]}. Note that you must ONLY output the translated result without any additional explanation:\n\n{text}'
    return dict(messages=[dict(role='user', content=p)], temperature=0, repeat_penalty=1.05, repeat_last_n=64, max_tokens=400)

def gemma(text, target='de', source='ar', before=(), glossary=True):
    """(system, user) for Gemma 4, a general model that does take a system prompt."""
    g = words(text, source) if glossary and target == 'de' else []; L = LANG[target]
    system = (f'You translate a Friday sermon (khutbah) into {L} for Muslims in a mosque. The text comes from speech recognition and may contain small mistakes; use the context to understand what was meant. '
              f'Translate faithfully and completely into natural {L}, add nothing, keep who does what. Translate only the text after "Text:" and reply with its translation only.')
    if g: system += ' Terms: ' + '; '.join(f'{a} = {b}' for a, b in g)
    bg = '\n'.join(f'{a}\n{b}'.strip() for a, b in before[-2:])
    return system, (f'Before (context only, already translated):\n{bg}\n\n' if bg else '') + f'Text: {text}'
