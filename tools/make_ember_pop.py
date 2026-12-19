#!/usr/bin/env python3
"""Build the original Ember Pop damage numerals. Requires only fontTools.
The outlines use a 720-unit cap, hand-shaped terminals, large counters,
and a subtle forward lean. No third-party font or generated raster atlas.
"""
from pathlib import Path
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.areaPen import AreaPen
from fontTools.pens.recordingPen import RecordingPen
from fontTools.pens.reverseContourPen import ReverseContourPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import parse_path

# Author in drawing coordinates; first path is the outside, the rest are counters.
DRAWINGS = {
    '0': ['M290 0 Q533 -8 541 324 Q557 698 323 719 Q55 738 46 386 Q25 28 290 0Z',
          'M290 165 Q210 166 221 374 Q228 570 311 557 Q393 548 375 343 Q362 163 290 165Z'],
    '1': ['M66 159 Q88 127 202 40 Q240 8 275 12 L329 16 Q365 19 365 59 L355 544 L419 549 Q448 551 444 589 L436 660 Q432 701 393 704 L92 709 Q48 710 49 671 L53 598 Q56 558 95 555 L171 548 L181 247 L115 285 Q90 299 71 272 L39 216 Q26 193 66 159Z'],
    '2': ['M40 190 Q34 112 112 49 Q175 -2 284 2 Q519 -5 528 176 Q544 319 375 433 L251 522 L450 506 Q510 498 516 541 L527 634 Q532 687 481 690 L96 719 Q34 725 26 668 L20 613 Q16 564 67 516 Q123 460 251 369 Q368 285 355 217 Q346 161 284 164 Q222 165 205 227 Q195 269 155 258 L76 235 Q43 226 40 190Z'],
    '3': ['M34 140 Q28 100 82 59 Q162 -2 291 1 Q486 -4 508 147 Q525 249 435 321 Q538 356 540 485 Q547 676 335 713 Q161 740 58 656 Q20 626 34 588 L62 519 Q79 481 112 505 Q197 564 280 558 Q364 554 359 489 Q355 432 263 435 L213 438 Q179 440 179 404 L181 336 Q182 299 212 292 Q340 266 338 209 Q337 156 277 155 Q222 152 140 203 Q101 229 77 200Z'],
    '4': ['M283 48 Q304 11 338 10 L431 13 Q481 14 478 61 L470 419 L516 420 Q554 421 552 458 L546 529 Q544 560 512 561 L465 565 L464 666 Q461 702 422 704 L333 708 Q295 709 296 666 L300 573 L84 585 Q37 588 31 547 L23 487 Q19 450 40 420Z',
          'M311 233 L193 430 L305 425Z'],
    '5': ['M109 19 L450 6 Q499 3 499 43 L494 138 Q493 168 461 170 L212 180 L205 286 Q238 271 284 268 Q500 257 527 456 Q554 667 341 708 Q148 742 41 652 Q11 629 29 597 L68 526 Q86 492 118 516 Q186 560 266 553 Q354 547 354 479 Q353 415 269 418 Q227 418 184 446 Q155 462 121 448 L67 425 Q36 414 39 378 L59 64 Q62 22 109 19Z'],
    '6': ['M379 0 Q422 -8 440 26 L471 97 Q487 131 448 145 Q293 198 244 275 Q283 257 326 258 Q507 250 530 422 Q566 655 369 711 Q113 776 56 535 Q-3 278 165 112 Q266 14 379 0Z',
          'M281 415 Q197 429 217 506 Q234 573 306 564 Q383 554 365 475 Q353 408 281 415Z'],
    '7': ['M81 22 L451 3 Q499 1 509 44 L524 106 Q533 144 509 188 Q370 421 284 663 Q268 712 223 714 L108 716 Q72 716 88 672 Q196 394 337 184 L79 202 Q34 206 30 170 L25 79 Q22 25 81 22Z'],
    '8': ['M270 2 Q461 -10 505 127 Q540 232 447 316 Q554 375 543 494 Q533 696 326 716 Q85 743 49 563 Q20 432 128 350 Q29 285 53 179 Q81 17 270 2Z',
          'M270 151 Q205 159 213 214 Q222 264 290 276 Q359 248 348 197 Q338 148 270 151Z',
          'M283 424 Q205 451 216 512 Q230 576 308 567 Q390 559 376 500 Q369 445 283 424Z'],
    '9': ['M220 718 Q174 731 157 688 L132 618 Q118 585 161 567 Q283 518 334 445 Q299 462 247 464 Q56 474 35 290 Q13 55 215 10 Q452 -45 511 162 Q564 347 456 517 Q355 672 220 718Z',
          'M251 157 Q178 171 192 245 Q202 321 278 310 Q359 298 340 226 Q325 148 251 157Z'],
}
ADVANCES = [625, 520, 605, 615, 628, 607, 617, 582, 632, 608]
def glyph(paths):
    pen = TTGlyphPen(None)
    for i, d in enumerate(paths):
        rec = RecordingPen()
        # A forward tilt within the glyph, not a tilted billboard.
        parse_path(d, TransformPen(rec, (1, 0, -.065, -1, 46, 714)))
        area = AreaPen(None)
        rec.replay(area)
        rec.replay(ReverseContourPen(pen) if (area.value > 0) == (i == 0) else pen)
    return pen.glyph()
def main():
    font = FontBuilder(1000, isTTF=True)
    order = ['.notdef'] + ['d' + d for d in DRAWINGS]
    font.setupGlyphOrder(order)
    font.setupCharacterMap({ord(d): 'd'+d for d in DRAWINGS})
    glyphs = {'.notdef': glyph([]), **{'d'+d: glyph(p) for d, p in DRAWINGS.items()}}
    font.setupGlyf(glyphs)
    font.setupHorizontalMetrics({'.notdef': (480, 0), **{
        'd'+d: (ADVANCES[int(d)], glyphs['d'+d].xMin) for d in DRAWINGS}})
    font.setupHorizontalHeader(ascent=820, descent=-120)
    font.setupNameTable(dict(familyName='Ember Pop', styleName='Bold', fullName='Ember Pop Bold',
        uniqueFontIdentifier='Emberwatch-EmberPop-Bold-1.0', psName='EmberPop-Bold',
        version='Version 1.0', copyright='Original artwork for Emberwatch.'))
    font.setupOS2(sTypoAscender=820, sTypoDescender=-120, usWinAscent=820,
                  usWinDescent=120, usWeightClass=850, sCapHeight=714)
    font.setupPost()
    font.font.recalcTimestamp=False
    font.font['head'].created=font.font['head'].modified=3786912000
    font.save(Path(__file__).resolve().parents[1] / 'assets' / 'ember-pop.ttf')
if __name__ == '__main__':
    main()
