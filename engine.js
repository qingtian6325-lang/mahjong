/**
 * Mahjong Game Engine & Rules (v3.0.0)
 * Complete 4-Player Mahjong with 4 Wild "飞" Tiles, 8 Flowers, Flower Kongs, Over-water (过水),
 * Exact DP Win Detection (including 8/9+飞, Seven Pairs, Thirteen Orphans, Four-Wild Tianhu),
 * Wild Chi / Wild Peng Combinations, Winning Pattern Analyzer, Ting Assistant & Master AI.
 */
(function() {
  'use strict';

  var WILD = 34;
  var HONORS = ['东', '南', '西', '北', '中', '发', '白'];
  var FLOWER_NAMES = ['春', '夏', '秋', '冬', '梅', '兰', '竹', '菊'];
  var FLOWER_COLORS = ['#178a4c', '#cf2e1f', '#c46a12', '#1f4e9c', '#c2437e', '#2a7f8f', '#178a4c', '#c46a12'];
  var WINDS = ['东', '南', '西', '北'];
  var BOT_NAMES = ['雀神阿强', '千王小美', '稳健老王'];
  var CN_NUM = ['一', '二', '三', '四', '五', '六', '七', '八', '九'];
  var YAOJIU = [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33];
  var YAOJIU_SET = {};
  for (var yk = 0; yk < YAOJIU.length; yk++) YAOJIU_SET[YAOJIU[yk]] = true;

  function isFlower(t) { return t >= 35 && t <= 42; }
  function isWild(t) { return t === WILD; }
  function isHonor(t) { return t >= 27 && t <= 33; }
  function isSuit(t) { return t >= 0 && t < 27; }

  function tileName(t) {
    if (t === WILD) return '飞';
    if (isFlower(t)) return FLOWER_NAMES[t - 35];
    if (t < 9) return CN_NUM[t] + '万';
    if (t < 18) return CN_NUM[t - 9] + '条';
    if (t < 27) return CN_NUM[t - 18] + '筒';
    return HONORS[t - 27];
  }

  function tileShortName(t) {
    if (t === WILD) return '飞';
    if (isFlower(t)) return FLOWER_NAMES[t - 35];
    if (t < 9) return (t + 1) + '万';
    if (t < 18) return (t - 8) + '条';
    if (t < 27) return (t - 17) + '筒';
    return HONORS[t - 27];
  }

  function tileSuit(t) {
    if (t === WILD) return 'wild';
    if (isFlower(t)) return 'flower';
    if (t < 9) return 'wan';
    if (t < 18) return 'tiao';
    if (t < 27) return 'tong';
    return 'zi';
  }

  /* ================= Traditional Authentic Tile Art ================= */
  var NAVY = '#1b2d69';   // Traditional cobalt / navy blue
  var RED = '#c0392b';    // Vermilion / crimson red
  var GREEN = '#1b7a43';  // Jade green
  var SERIF = "'KaiTi', 'STKaiti', 'Kaiti SC', 'Songti SC', 'SimSun', serif";
  var wildGradSeq = 0;

  // Concentric target dot for 筒子 (Pins / Dots)
  function concentricDot(x, y, r, color) {
    var r1 = r;
    var r2 = (r * 0.58).toFixed(1);
    var r3 = (r * 0.25).toFixed(1);
    var sw1 = (r * 0.28).toFixed(1);
    var sw2 = (r * 0.16).toFixed(1);
    return '<circle cx="' + x + '" cy="' + y + '" r="' + r1 + '" fill="none" stroke="' + color + '" stroke-width="' + sw1 + '"/>' +
      '<circle cx="' + x + '" cy="' + y + '" r="' + r2 + '" fill="none" stroke="' + color + '" stroke-width="' + sw2 + '"/>' +
      '<circle cx="' + x + '" cy="' + y + '" r="' + r3 + '" fill="' + color + '"/>';
  }

  // 1筒: Ornate concentric rosette mandala
  function rosette1Tong() {
    return '<g transform="translate(20,28)">' +
      '<circle cx="0" cy="0" r="14.8" fill="none" stroke="' + GREEN + '" stroke-width="2.2"/>' +
      '<circle cx="0" cy="0" r="13.2" fill="none" stroke="' + GREEN + '" stroke-width="0.8" stroke-dasharray="2 1.4"/>' +
      '<circle cx="0" cy="0" r="10.2" fill="none" stroke="' + RED + '" stroke-width="2.6"/>' +
      '<circle cx="0" cy="0" r="8.2" fill="none" stroke="' + RED + '" stroke-width="0.8" stroke-dasharray="1.5 1.5"/>' +
      '<circle cx="0" cy="0" r="5.6" fill="none" stroke="' + GREEN + '" stroke-width="1.8"/>' +
      '<circle cx="0" cy="0" r="3.2" fill="' + RED + '"/>' +
      '<circle cx="0" cy="0" r="1.2" fill="#ffffff"/>' +
      '</g>';
  }

  // Notched authentic bamboo stick for 条子 (Bamboos)
  function bambooStick(x, y, color, scale, angle) {
    var tr = 'translate(' + x + ',' + y + ')';
    if (scale && scale !== 1) tr += ' scale(' + scale + ')';
    if (angle) tr += ' rotate(' + angle + ')';
    return '<g transform="' + tr + '">' +
      '<path d="M-2.2 -6.2 C-2.4 -4.5, -2.8 -2.2, -1.8 -0.6 C-1.3 0, -1.3 0, -1.8 0.6 C-2.8 2.2, -2.4 4.5, -2.2 6.2 C-1.3 7, 1.3 7, 2.2 6.2 C2.4 4.5, 2.8 2.2, 1.8 0.6 C1.3 0, 1.3 0, 1.8 -0.6 C2.8 -2.2, 2.4 -4.5, 2.2 -6.2 C1.3 -7, -1.3 -7, -2.2 -6.2 Z" fill="' + color + '"/>' +
      '<line x1="-1.8" y1="0" x2="1.8" y2="0" stroke="rgba(0,0,0,0.3)" stroke-width="0.8"/>' +
      '<line x1="-0.7" y1="-5.5" x2="-0.7" y2="5.5" stroke="rgba(255,255,255,0.45)" stroke-width="0.7"/>' +
      '</g>';
  }

  // 1条: Authentic Chinese Sparrow / Peacock (幺鸡)
  function bird1Tiao() {
    return '<g transform="translate(20, 27) scale(0.92)">' +
      '<path d="M -15 10 L 15 10" stroke="' + GREEN + '" stroke-width="2.4" stroke-linecap="round"/>' +
      '<line x1="-8" y1="10" x2="-6" y2="13" stroke="' + GREEN + '" stroke-width="1.5"/>' +
      '<line x1="-3" y1="5" x2="-5" y2="10" stroke="' + RED + '" stroke-width="1.8"/>' +
      '<line x1="2" y1="5" x2="4" y2="10" stroke="' + RED + '" stroke-width="1.8"/>' +
      '<path d="M -2 7 C -7 14, -13 18, -14 24 C -11 21, -6 16, 0 8" fill="' + GREEN + '"/>' +
      '<path d="M 1 6 C 0 14, 2 20, 3 25 C 2 19, 2 13, 3 7" fill="' + NAVY + '"/>' +
      '<path d="M -7 18 C -11 22, -14 25, -15 26 C -12 24, -8 20, -5 16" fill="' + RED + '"/>' +
      '<path d="M -7 -4 C -8 3, -4 7, 1 7 C 6 7, 9 3, 7 -4 Z" fill="' + NAVY + '"/>' +
      '<path d="M -6 -1 C -3 2, 2 3, 6 0" fill="none" stroke="#ffffff" stroke-width="1.2"/>' +
      '<path d="M -5 3 C -2 5, 2 5, 5 3" fill="none" stroke="#ffffff" stroke-width="1.2"/>' +
      '<path d="M -1 -6 C 6 -8, 12 -4, 10 3 C 8 8, 3 8, 0 5 Z" fill="' + GREEN + '"/>' +
      '<path d="M 2 -3 C 6 -3, 8 0, 7 4" fill="none" stroke="rgba(255,255,255,0.5)" stroke-width="1"/>' +
      '<circle cx="-4" cy="-8" r="4.5" fill="' + NAVY + '"/>' +
      '<circle cx="-5.5" cy="-8.5" r="1.3" fill="#ffffff"/>' +
      '<circle cx="-5.8" cy="-8.5" r="0.6" fill="#000000"/>' +
      '<polygon points="-8,-9.5 -13,-8 -8,-6.5" fill="' + RED + '"/>' +
      '<path d="M -3 -12 C -5 -15, -8 -13, -7 -10 C -8 -10, -9 -11, -8 -9 Z" fill="' + RED + '"/>' +
      '</g>';
  }

  // 8条: Authentic M-shape curved bamboo shoots (青八条)
  function stems8Tiao() {
    return (
      bambooStick(10.5, 18, GREEN, 0.82, 28) +
      bambooStick(17, 13, GREEN, 0.82, -28) +
      bambooStick(23, 13, GREEN, 0.82, 28) +
      bambooStick(29.5, 18, GREEN, 0.82, -28) +
      bambooStick(10.5, 39, GREEN, 0.82, 28) +
      bambooStick(17, 34, GREEN, 0.82, -28) +
      bambooStick(23, 34, GREEN, 0.82, 28) +
      bambooStick(29.5, 39, GREEN, 0.82, -28)
    );
  }

  // Flower / Season Tile SVG (35 - 42)
  function flowerTileSVG(t) {
    var idx = t - 35;
    var names = ['春', '夏', '秋', '冬', '梅', '兰', '竹', '菊'];
    var numChars = ['一', '二', '三', '四', '1', '2', '3', '4'];
    var name = names[idx];
    var num = numChars[idx];
    var isSeason = idx < 4;
    var badgeCol = isSeason ? RED : NAVY;

    var out = '';
    out += '<text x="9" y="14" font-size="12" font-weight="900" fill="' + badgeCol + '" font-family="' + SERIF + '">' + num + '</text>';
    out += '<rect x="23" y="5" width="13" height="12" rx="3" fill="' + badgeCol + '" opacity="0.12"/>';
    out += '<text x="29.5" y="14.5" text-anchor="middle" font-size="9.5" font-weight="bold" fill="' + badgeCol + '" font-family="' + SERIF + '">' + name + '</text>';

    if (idx === 0) {
      out += '<g transform="translate(20,35)">' +
        '<path d="M -6 16 Q -2 4 4 -6 Q 6 -10 10 -14" stroke="' + NAVY + '" stroke-width="1.8" fill="none" stroke-linecap="round"/>' +
        '<circle cx="-2" cy="2" r="4.5" fill="' + RED + '"/>' +
        '<circle cx="-2" cy="2" r="1.5" fill="#f5cd79"/>' +
        '<circle cx="6" cy="-4" r="3.6" fill="' + RED + '"/>' +
        '<circle cx="6" cy="-4" r="1.2" fill="#f5cd79"/>' +
        '<path d="M 2 8 Q 8 6 10 0" stroke="' + GREEN + '" stroke-width="1.5" fill="none"/>' +
        '</g>';
    } else if (idx === 1) {
      out += '<g transform="translate(20,35)">' +
        '<path d="M 0 16 L 0 -2" stroke="' + GREEN + '" stroke-width="2" stroke-linecap="round"/>' +
        '<path d="M 0 -2 C -7 -6, -9 -14, 0 -16 C 9 -14, 7 -6, 0 -2 Z" fill="' + RED + '"/>' +
        '<path d="M -4 -4 C -11 -6, -11 -12, -4 -13" fill="none" stroke="' + RED + '" stroke-width="1.5"/>' +
        '<path d="M 4 -4 C 11 -6, 11 -12, 4 -13" fill="none" stroke="' + RED + '" stroke-width="1.5"/>' +
        '<ellipse cx="-6" cy="10" rx="6" ry="2.5" fill="' + GREEN + '"/>' +
        '</g>';
    } else if (idx === 2) {
      out += '<g transform="translate(20,35)">' +
        '<path d="M 0 16 Q -4 6 2 -2" stroke="' + NAVY + '" stroke-width="1.8" fill="none"/>' +
        '<circle cx="2" cy="-6" r="7" fill="' + RED + '"/>' +
        '<circle cx="2" cy="-6" r="4.5" fill="#e67e22"/>' +
        '<circle cx="2" cy="-6" r="2.2" fill="#f1c40f"/>' +
        '<path d="M -2 6 C -8 4, -8 0, -4 0" fill="' + GREEN + '"/>' +
        '<path d="M 3 4 C 9 2, 9 -2, 5 -2" fill="' + GREEN + '"/>' +
        '</g>';
    } else if (idx === 3) {
      out += '<g transform="translate(20,35)">' +
        '<path d="M -4 16 L -4 -12" stroke="' + GREEN + '" stroke-width="2.5" stroke-linecap="round"/>' +
        '<path d="M 5 16 L 5 -8" stroke="' + GREEN + '" stroke-width="2" stroke-linecap="round"/>' +
        '<path d="M -4 4 Q -12 2 -10 -4" stroke="' + GREEN + '" stroke-width="1.5" fill="none"/>' +
        '<path d="M -4 -4 Q -12 -6 -10 -12" stroke="' + GREEN + '" stroke-width="1.5" fill="none"/>' +
        '<path d="M 5 2 Q 13 0 11 -6" stroke="' + GREEN + '" stroke-width="1.5" fill="none"/>' +
        '</g>';
    } else if (idx === 4) {
      out += '<g transform="translate(20,35)">' +
        '<path d="M -8 16 Q 0 4 6 -8" stroke="' + NAVY + '" stroke-width="1.8" fill="none" stroke-linecap="round"/>' +
        '<circle cx="4" cy="-8" r="5" fill="' + RED + '"/>' +
        '<circle cx="-3" cy="2" r="4.2" fill="' + RED + '"/>' +
        '<circle cx="4" cy="-8" r="1.5" fill="#ffd32a"/>' +
        '<circle cx="-3" cy="2" r="1.3" fill="#ffd32a"/>' +
        '<path d="M 3 6 Q 10 4 8 -1" stroke="' + GREEN + '" stroke-width="1.5" fill="none"/>' +
        '</g>';
    } else if (idx === 5) {
      out += '<g transform="translate(20,35)">' +
        '<path d="M -6 16 Q -2 6 2 -2" stroke="' + GREEN + '" stroke-width="1.8" fill="none"/>' +
        '<path d="M 2 -2 C -5 -6, -6 -14, 2 -16 C 10 -14, 9 -6, 2 -2 Z" fill="' + NAVY + '"/>' +
        '<circle cx="2" cy="-9" r="2" fill="' + RED + '"/>' +
        '<path d="M -8 16 C -12 6, -6 -6, 2 -8" stroke="' + GREEN + '" stroke-width="1.4" fill="none"/>' +
        '<path d="M -2 16 C 8 8, 12 -2, 8 -12" stroke="' + GREEN + '" stroke-width="1.4" fill="none"/>' +
        '</g>';
    } else if (idx === 6) {
      out += '<g transform="translate(20,35)">' +
        '<path d="M -3 16 L -3 -14" stroke="' + GREEN + '" stroke-width="2.6" stroke-linecap="round"/>' +
        '<line x1="-5" y1="2" x2="-1" y2="2" stroke="rgba(0,0,0,0.3)" stroke-width="1"/>' +
        '<line x1="-5" y1="-6" x2="-1" y2="-6" stroke="rgba(0,0,0,0.3)" stroke-width="1"/>' +
        '<path d="M 5 16 L 5 -6" stroke="' + GREEN + '" stroke-width="2" stroke-linecap="round"/>' +
        '<path d="M -3 -6 Q -11 -8 -10 -14 Q -6 -10 -3 -7" fill="' + GREEN + '"/>' +
        '<path d="M -3 2 Q -11 0 -9 -6 Q -5 -2 -3 1" fill="' + GREEN + '"/>' +
        '<path d="M 5 2 Q 13 0 11 -6 Q 7 -2 5 1" fill="' + GREEN + '"/>' +
        '</g>';
    } else if (idx === 7) {
      out += '<g transform="translate(20,35)">' +
        '<path d="M 0 16 L 0 4" stroke="' + GREEN + '" stroke-width="2"/>' +
        '<circle cx="0" cy="-4" r="8" fill="' + RED + '"/>' +
        '<circle cx="0" cy="-4" r="5.5" fill="#f39c12"/>' +
        '<circle cx="0" cy="-4" r="3" fill="#f1c40f"/>' +
        '<path d="M -2 10 C -8 8, -9 2, -4 4" fill="' + GREEN + '"/>' +
        '<path d="M 2 8 C 8 6, 9 0, 4 2" fill="' + GREEN + '"/>' +
        '</g>';
    }
    return out;
  }

  var _svgCache = {};

  function faceSVG(t) {
    if (_svgCache[t]) return _svgCache[t];
    var res = _buildFaceSVG(t);
    _svgCache[t] = res;
    return res;
  }

  function _buildFaceSVG(t) {
    var s = '<svg viewBox="0 0 40 56" class="tile-face-svg" aria-hidden="true">';

    // 1. 飞牌 (Wild Tile - 34) — cached crisp imperial gold frame (zero dynamic defs overhead)
    if (t === WILD) {
      return s +
        '<rect x="2.2" y="2.2" width="35.6" height="51.6" rx="3.5" fill="none" stroke="#d99a16" stroke-width="1.8"/>' +
        '<rect x="4.5" y="4.5" width="31" height="47" rx="2.2" fill="none" stroke="#e5b842" stroke-width="0.7" stroke-dasharray="2.5 1.5"/>' +
        '<text x="20" y="35" text-anchor="middle" font-size="27" font-weight="900" fill="' + RED + '" font-family="' + SERIF + '">飛</text>' +
        '<rect x="7" y="41.5" width="26" height="9.5" rx="4.75" fill="#d49617"/>' +
        '<text x="20" y="48.8" text-anchor="middle" font-size="7.2" font-weight="900" fill="#fff9db">万能</text>' +
        '</svg>';
    }

    // 2. 花牌 (Flowers - 35 to 42)
    if (isFlower(t)) {
      return s + flowerTileSVG(t) + '</svg>';
    }

    // 3. 万子 (Wan - 0 to 8)
    if (t < 9) {
      var wanNum = ['一', '二', '三', '四', '伍', '六', '七', '八', '九'][t];
      return s +
        '<text x="20" y="24" text-anchor="middle" font-size="19" font-weight="900" fill="' + NAVY + '" font-family="' + SERIF + '">' + wanNum + '</text>' +
        '<text x="20" y="47" text-anchor="middle" font-size="20" font-weight="900" fill="' + RED + '" font-family="' + SERIF + '">萬</text>' +
        '</svg>';
    }

    // 4. 条子 (Bamboo / Sou - 9 to 17)
    if (t < 18) {
      var n = t - 8;
      if (n === 1) return s + bird1Tiao() + '</svg>';
      if (n === 2) return s + bambooStick(20, 17, GREEN) + bambooStick(20, 39, GREEN) + '</svg>';
      if (n === 3) return s + bambooStick(20, 15, GREEN) + bambooStick(13, 38, GREEN) + bambooStick(27, 38, GREEN) + '</svg>';
      if (n === 4) {
        return s +
          bambooStick(13, 17, GREEN) + bambooStick(27, 17, GREEN) +
          bambooStick(13, 39, GREEN) + bambooStick(27, 39, GREEN) + '</svg>';
      }
      if (n === 5) {
        return s +
          bambooStick(13, 16, GREEN) + bambooStick(27, 16, GREEN) +
          bambooStick(20, 28, RED) +
          bambooStick(13, 40, GREEN) + bambooStick(27, 40, GREEN) + '</svg>';
      }
      if (n === 6) {
        return s +
          bambooStick(12, 17, GREEN) + bambooStick(20, 17, GREEN) + bambooStick(28, 17, GREEN) +
          bambooStick(12, 39, GREEN) + bambooStick(20, 39, GREEN) + bambooStick(28, 39, GREEN) + '</svg>';
      }
      if (n === 7) {
        return s +
          bambooStick(20, 13, RED) +
          bambooStick(12, 28, GREEN) + bambooStick(20, 28, GREEN) + bambooStick(28, 28, GREEN) +
          bambooStick(12, 43, GREEN) + bambooStick(20, 43, GREEN) + bambooStick(28, 43, GREEN) + '</svg>';
      }
      if (n === 8) return s + stems8Tiao() + '</svg>';
      if (n === 9) {
        return s +
          bambooStick(12, 14, GREEN) + bambooStick(12, 28, GREEN) + bambooStick(12, 42, GREEN) +
          bambooStick(20, 14, RED) + bambooStick(20, 28, RED) + bambooStick(20, 42, RED) +
          bambooStick(28, 14, GREEN) + bambooStick(28, 28, GREEN) + bambooStick(28, 42, GREEN) + '</svg>';
      }
    }

    // 5. 筒子 (Dots / Pin - 18 to 26)
    if (t < 27) {
      var n2 = t - 17;
      if (n2 === 1) return s + rosette1Tong() + '</svg>';
      if (n2 === 2) return s + concentricDot(20, 16, 6.4, GREEN) + concentricDot(20, 40, 6.4, NAVY) + '</svg>';
      if (n2 === 3) return s + concentricDot(11, 13, 5.2, GREEN) + concentricDot(20, 28, 5.2, RED) + concentricDot(29, 43, 5.2, NAVY) + '</svg>';
      if (n2 === 4) {
        return s +
          concentricDot(13, 16, 5.2, NAVY) + concentricDot(27, 16, 5.2, GREEN) +
          concentricDot(13, 40, 5.2, GREEN) + concentricDot(27, 40, 5.2, NAVY) + '</svg>';
      }
      if (n2 === 5) {
        return s +
          concentricDot(12, 15, 4.8, NAVY) + concentricDot(28, 15, 4.8, GREEN) +
          concentricDot(20, 28, 5.8, RED) +
          concentricDot(12, 41, 4.8, GREEN) + concentricDot(28, 41, 4.8, NAVY) + '</svg>';
      }
      if (n2 === 6) {
        return s +
          concentricDot(13, 14, 4.8, GREEN) + concentricDot(27, 14, 4.8, GREEN) +
          concentricDot(13, 29, 4.8, RED) + concentricDot(27, 29, 4.8, RED) +
          concentricDot(13, 43, 4.8, RED) + concentricDot(27, 43, 4.8, RED) + '</svg>';
      }
      if (n2 === 7) {
        return s +
          concentricDot(11, 12, 4.2, GREEN) + concentricDot(20, 17, 4.2, GREEN) + concentricDot(29, 22, 4.2, GREEN) +
          concentricDot(13, 34, 4.5, RED) + concentricDot(27, 34, 4.5, RED) +
          concentricDot(13, 46, 4.5, RED) + concentricDot(27, 46, 4.5, RED) + '</svg>';
      }
      if (n2 === 8) {
        return s +
          concentricDot(13, 11, 4.2, NAVY) + concentricDot(13, 22, 4.2, NAVY) +
          concentricDot(13, 33, 4.2, NAVY) + concentricDot(13, 44, 4.2, NAVY) +
          concentricDot(27, 11, 4.2, NAVY) + concentricDot(27, 22, 4.2, NAVY) +
          concentricDot(27, 33, 4.2, NAVY) + concentricDot(27, 44, 4.2, NAVY) + '</svg>';
      }
      if (n2 === 9) {
        return s +
          concentricDot(11, 13, 4.2, GREEN) + concentricDot(20, 13, 4.2, GREEN) + concentricDot(29, 13, 4.2, GREEN) +
          concentricDot(11, 28, 4.2, RED) + concentricDot(20, 28, 4.2, RED) + concentricDot(29, 28, 4.2, RED) +
          concentricDot(11, 43, 4.2, NAVY) + concentricDot(20, 43, 4.2, NAVY) + concentricDot(29, 43, 4.2, NAVY) + '</svg>';
      }
    }

    // 6. 字牌 (Honors - 27 to 33)
    var h = t - 27;
    if (h === 4) {
      return s + '<text x="20" y="38" text-anchor="middle" font-size="28" font-weight="900" fill="' + RED + '" font-family="' + SERIF + '">中</text></svg>';
    }
    if (h === 5) {
      return s + '<text x="20" y="38" text-anchor="middle" font-size="28" font-weight="900" fill="' + GREEN + '" font-family="' + SERIF + '">發</text></svg>';
    }
    if (h === 6) {
      return s +
        '<rect x="8" y="9" width="24" height="38" rx="3.5" fill="none" stroke="' + NAVY + '" stroke-width="2"/>' +
        '<rect x="11.5" y="12.5" width="17" height="31" rx="2" fill="none" stroke="' + NAVY + '" stroke-width="1"/>' +
        '</svg>';
    }
    var windChars = ['東', '南', '西', '北'];
    return s + '<text x="20" y="38" text-anchor="middle" font-size="28" font-weight="900" fill="' + NAVY + '" font-family="' + SERIF + '">' + windChars[h] + '</text></svg>';
  }

  function tileHTML(t, extraClass, opts) {
    opts = opts || {};
    var cls = 'mj-tile' + (extraClass ? ' ' + extraClass : '');
    var suit = tileSuit(t);
    cls += ' suit-' + suit;
    if (t === WILD) cls += ' is-wild';
    var wildTag = '';
    if (t === WILD && opts.wildAs !== undefined && opts.wildAs !== null && opts.wildAs >= 0 && opts.wildAs < 34) {
      wildTag = '<span class="wild-as-badge">代' + tileShortName(opts.wildAs) + '</span>';
    }
    var customBadge = opts.badge ? '<span class="' + (opts.badgeClass || 'tile-corner-badge') + '">' + opts.badge + '</span>' : '';
    var dataIndexAttr = (opts.dataIndex !== undefined && opts.dataIndex !== null) ? ' data-index="' + opts.dataIndex + '"' : '';
    var styleAttr = opts.style ? ' style="' + opts.style + '"' : '';
    var overlayHtml = opts.overlayHtml || '';
    return '<div class="' + cls + '"' + dataIndexAttr + styleAttr + ' data-tile="' + t + '">' +
      '<div class="tile-3d-wrap">' +
        '<div class="tile-back"></div>' +
        '<div class="tile-edge"></div>' +
        '<div class="tile-face">' + faceSVG(t) + '</div>' +
      '</div>' +
      wildTag +
      customBadge +
      overlayHtml +
    '</div>';
  }

  function backHTML(extraClass) {
    var cls = 'mj-tile tile-covered' + (extraClass ? ' ' + extraClass : '');
    return '<div class="' + cls + '">' +
      '<div class="tile-3d-wrap">' +
        '<div class="tile-back-only"></div>' +
      '</div>' +
    '</div>';
  }

  /* ================= Exact Win Detection (with 4 Wild "飞") ================= */
  function countsOf(hand) {
    var c = new Array(34).fill(0), w = 0;
    if (!hand) return { c: c, w: 0 };
    for (var i = 0; i < hand.length; i++) {
      if (hand[i] === WILD) w++;
      else if (hand[i] >= 0 && hand[i] < 34) c[hand[i]]++;
    }
    return { c: c, w: w };
  }

  function hasFourWilds(hand) {
    return countsOf(hand).w >= 4;
  }

  // Exact memoized DP: minimum wilds needed to partition a single 9-tile suit array into valid melds (triplets & sequences)
  // Handles EVERY wild placement including 8+9+飞 -> [7(飞), 8, 9] and 1+3+飞 -> [1, 2(飞), 3]!
  var suitMeldMemo = {};
  function minWildsForSuitArr(s) {
    var key = 0;
    for (var k = 0; k < 9; k++) key = key * 5 + s[k];
    if (key === 0) return 0;
    var cached = suitMeldMemo[key];
    if (cached !== undefined) return cached;

    var i = 0;
    while (i < 9 && s[i] === 0) i++;
    var best = 99;

    // 1. Triplet at i:
    if (s[i] >= 3) {
      s[i] -= 3;
      var r3 = minWildsForSuitArr(s);
      if (r3 < best) best = r3;
      s[i] += 3;
    }
    if (s[i] >= 2) {
      s[i] -= 2;
      var r2 = 1 + minWildsForSuitArr(s);
      if (r2 < best) best = r2;
      s[i] += 2;
    }
    s[i] -= 1;
    var r1 = 2 + minWildsForSuitArr(s);
    if (r1 < best) best = r1;
    s[i] += 1;

    // 2. Sequence starting at i: [i, i+1, i+2] (i <= 6)
    if (i <= 6) {
      var wNeed = 0;
      var u1 = s[i + 1] > 0 ? 1 : 0; if (!u1) wNeed++;
      var u2 = s[i + 2] > 0 ? 1 : 0; if (!u2) wNeed++;
      s[i]--; s[i + 1] -= u1; s[i + 2] -= u2;
      var rs1 = wNeed + minWildsForSuitArr(s);
      if (rs1 < best) best = rs1;
      s[i]++; s[i + 1] += u1; s[i + 2] += u2;
    }

    // 3. Sequence centered at i: [i-1(wild), i, i+1] (1 <= i <= 7)
    // Crucial for cases like [8万, 9万, 飞] -> [7(飞), 8万, 9万] costing only 1 wild!
    if (i >= 1 && i <= 7 && s[i + 1] > 0) {
      s[i]--; s[i + 1]--;
      var rs2 = 1 + minWildsForSuitArr(s);
      if (rs2 < best) best = rs2;
      s[i]++; s[i + 1]++;
    }

    suitMeldMemo[key] = best;
    return best;
  }

  function minWildsForAllMelds(c) {
    var need = 0;
    // 3 suits (万/条/筒)
    for (var suit = 0; suit < 3; suit++) {
      var b = suit * 9;
      var sArr = [c[b], c[b + 1], c[b + 2], c[b + 3], c[b + 4], c[b + 5], c[b + 6], c[b + 7], c[b + 8]];
      need += minWildsForSuitArr(sArr);
    }
    // 7 honors (东南西北中发白): can only form triplets
    for (var h = 27; h < 34; h++) {
      var rem = c[h] % 3;
      if (rem === 1) need += 2;
      else if (rem === 2) need += 1;
    }
    return need;
  }

  function meldsOk(c, w) {
    var need = minWildsForAllMelds(c);
    return need <= w && ((w - need) % 3 === 0);
  }

  function isSevenPairsCounts(c0, w0) {
    var sum = 0, odd = 0;
    for (var t = 0; t < 34; t++) {
      sum += c0[t];
      if (c0[t] % 2 === 1) odd++;
    }
    if (sum + w0 !== 14) return false;
    return odd <= w0 && ((w0 - odd) % 2 === 0);
  }

  function isThirteenOrphansCounts(c0, w0) {
    var sum = 0;
    for (var t = 0; t < 34; t++) {
      if (c0[t] > 0 && !YAOJIU_SET[t]) return false;
      sum += c0[t];
    }
    if (sum + w0 !== 14) return false;
    var missing = 0;
    var pairCount = 0;
    for (var i = 0; i < YAOJIU.length; i++) {
      var cnt = c0[YAOJIU[i]];
      if (cnt === 0) missing++;
      else if (cnt === 2) pairCount++;
      else if (cnt >= 3) return false;
    }
    if (pairCount > 1) return false;
    var need = missing + (pairCount === 0 ? 1 : 0);
    return need === w0;
  }

  function isStandardWinCounts(c0, w0) {
    for (var t = 0; t < 34; t++) {
      if (c0[t] >= 2) {
        c0[t] -= 2;
        var ok1 = meldsOk(c0, w0);
        c0[t] += 2;
        if (ok1) return true;
      }
      if (c0[t] >= 1 && w0 >= 1) {
        c0[t] -= 1;
        var ok2 = meldsOk(c0, w0 - 1);
        c0[t] += 1;
        if (ok2) return true;
      }
    }
    if (w0 >= 2 && meldsOk(c0, w0 - 2)) return true;
    return false;
  }

  function isPureTripletsCounts(c0, w0) {
    function tripletsOk(c, w) {
      var need = 0;
      for (var k = 0; k < 34; k++) {
        var r = c[k] % 3;
        if (r === 1) need += 2;
        else if (r === 2) need += 1;
      }
      return need <= w && ((w - need) % 3 === 0);
    }
    for (var t = 0; t < 34; t++) {
      if (c0[t] >= 2) {
        c0[t] -= 2;
        var ok1 = tripletsOk(c0, w0);
        c0[t] += 2;
        if (ok1) return true;
      }
      if (c0[t] >= 1 && w0 >= 1) {
        c0[t] -= 1;
        var ok2 = tripletsOk(c0, w0 - 1);
        c0[t] += 1;
        if (ok2) return true;
      }
    }
    if (w0 >= 2 && tripletsOk(c0, w0 - 2)) return true;
    return false;
  }

  function canWinCounts(c0, w0, meldCount) {
    var sum = 0;
    for (var k = 0; k < 34; k++) sum += c0[k];
    var total = sum + w0;
    if (total + meldCount * 3 !== 14 || total % 3 !== 2) return false;

    // 1. 四飞齐聚 (All 4 wilds in hand = instant win!)
    if (w0 >= 4) return true;

    // 2. Standard 4 Melds + 1 Pair (exact DP with wilds)
    if (isStandardWinCounts(c0, w0)) return true;

    // 3. Special Closed Hands (meldCount === 0): 七对子 & 十三幺
    if (meldCount === 0 && total === 14) {
      if (isSevenPairsCounts(c0, w0)) return true;
      if (isThirteenOrphansCounts(c0, w0)) return true;
    }

    return false;
  }

  function canWinHand(hand, meldCount) {
    var o = countsOf(hand);
    return canWinCounts(o.c, o.w, meldCount || 0);
  }

  function canWinWithTile(hand, meldCount, tile) {
    if (tile === WILD) {
      var o = countsOf(hand);
      return canWinCounts(o.c, o.w + 1, meldCount || 0);
    }
    return canWinHand(hand.concat([tile]), meldCount || 0);
  }

  /* ================= Winning Pattern Analyzer (华丽牌型播报) ================= */
  function analyzeWinPatterns(hand, melds, flowers, ctx) {
    ctx = ctx || {};
    melds = melds || [];
    var fullHand = hand ? hand.slice() : [];
    if (ctx.winTile !== undefined && ctx.winTile !== null && !ctx.isZimo && !ctx.isOpeningFourWilds) {
      if (fullHand.length + melds.length * 3 === 13) {
        fullHand.push(ctx.winTile);
      }
    }

    var o = countsOf(fullHand);
    var badges = [];
    var primaryTitle = ctx.isZimo ? '自摸胡' : '胡牌';

    // Collect all non-wild tile types across hand + exposed melds (counting wildAs for exposed wilds!)
    var allSuitSet = {};
    var hasHonors = false;
    var hasAnyWild = o.w > 0;
    var hasChi = false;
    var hasExposedMeld = false;

    for (var i = 0; i < fullHand.length; i++) {
      var ht = fullHand[i];
      if (ht === WILD) continue;
      if (isSuit(ht)) allSuitSet[Math.floor(ht / 9)] = true;
      else if (isHonor(ht)) hasHonors = true;
    }
    for (var m = 0; m < melds.length; m++) {
      var md = melds[m];
      if (md.kind === 'chi') hasChi = true;
      if (md.kind !== 'concealed') hasExposedMeld = true;
      if (md.usesWild) hasAnyWild = true;
      var mtiles = md.tiles || [];
      for (var j = 0; j < mtiles.length; j++) {
        var mt = mtiles[j];
        if (mt === WILD) {
          hasAnyWild = true;
          if (md.wildAs !== undefined && md.wildAs !== null) mt = md.wildAs;
          else continue;
        }
        if (isSuit(mt)) allSuitSet[Math.floor(mt / 9)] = true;
        else if (isHonor(mt)) hasHonors = true;
      }
    }
    var suitCount = Object.keys(allSuitSet).length;

    // 1. 四飞天胡 / 天胡 / 四飞齐聚
    if (ctx.isOpeningFourWilds || (ctx.isOpening && o.w >= 4)) {
      badges.push('四飞天胡');
      primaryTitle = '四飞天胡';
    } else if (ctx.isOpening) {
      badges.push('天胡');
      primaryTitle = '天胡';
    } else if (o.w >= 4) {
      badges.push('四飞齐聚');
      primaryTitle = '四飞齐聚';
    }

    // 2. 十三幺
    if (melds.length === 0 && isThirteenOrphansCounts(o.c, o.w)) {
      badges.push('十三幺');
      if (primaryTitle === '自摸胡' || primaryTitle === '胡牌') primaryTitle = '十三幺';
    }

    // 3. 字一色 / 清一色 / 混一色
    if (suitCount === 0 && hasHonors) {
      badges.push('字一色');
      if (primaryTitle === '自摸胡' || primaryTitle === '胡牌') primaryTitle = '字一色';
    } else if (suitCount === 1 && !hasHonors) {
      badges.push('清一色');
      if (primaryTitle === '自摸胡' || primaryTitle === '胡牌') primaryTitle = '清一色';
    } else if (suitCount === 1 && hasHonors) {
      badges.push('混一色');
      if (primaryTitle === '自摸胡' || primaryTitle === '胡牌') primaryTitle = '混一色';
    }

    // 4. 七对子 / 豪华七对
    if (melds.length === 0 && isSevenPairsCounts(o.c, o.w) && !isStandardWinCounts(o.c, o.w)) {
      var hasQuad = false;
      for (var qt = 0; qt < 34; qt++) if (o.c[qt] === 4) hasQuad = true;
      var qdLabel = hasQuad ? '豪华七对' : '七对子';
      badges.push(qdLabel);
      if (primaryTitle === '自摸胡' || primaryTitle === '胡牌') primaryTitle = qdLabel;
    } else if (melds.length === 0 && isSevenPairsCounts(o.c, o.w) && o.w < 4) {
      // Even if also valid standard, celebrate 豪华七对 when has a quad
      var hasQuad2 = false;
      for (var qt2 = 0; qt2 < 34; qt2++) if (o.c[qt2] === 4) hasQuad2 = true;
      if (hasQuad2) {
        badges.push('豪华七对');
        if (primaryTitle === '自摸胡' || primaryTitle === '胡牌') primaryTitle = '豪华七对';
      }
    }

    // 5. 大三元 (中31, 发32, 白33)
    var dragonMelds = 0;
    for (var d = 31; d <= 33; d++) {
      var hasDM = false;
      for (var dm = 0; dm < melds.length; dm++) {
        var md2 = melds[dm];
        if (md2.kind !== 'chi' && ((md2.tiles && md2.tiles[0] === d) || md2.wildAs === d)) hasDM = true;
      }
      if (hasDM || o.c[d] >= 3) dragonMelds++;
    }
    if (dragonMelds === 3) {
      badges.push('大三元');
      if (primaryTitle === '自摸胡' || primaryTitle === '胡牌') primaryTitle = '大三元';
    }

    // 6. 碰碰胡
    if (!hasChi && o.w < 4 && isPureTripletsCounts(o.c, o.w)) {
      badges.push('碰碰胡');
      if (primaryTitle === '自摸胡' || primaryTitle === '胡牌') primaryTitle = '碰碰胡';
    }

    // 7. Contextual honors
    if (ctx.isAfterKong && ctx.isZimo) {
      badges.push('杠上开花');
      if (primaryTitle === '自摸胡' || primaryTitle === '胡牌') primaryTitle = '杠上开花';
    }
    if (ctx.isLastTile) {
      badges.push('海底捞月');
      if (primaryTitle === '自摸胡' || primaryTitle === '胡牌') primaryTitle = '海底捞月';
    }
    if (melds.length === 4 && hasExposedMeld) {
      badges.push('全求人');
    }
    if (!hasExposedMeld && !ctx.isOpeningFourWilds) {
      badges.push('门前清');
    }
    if (!hasAnyWild) {
      badges.push('无飞硬胡');
    }
    if (ctx.isZimo && badges.indexOf('四飞天胡') < 0 && badges.indexOf('天胡') < 0) {
      badges.push('自摸');
    } else if (!ctx.isZimo && !ctx.isOpeningFourWilds) {
      badges.push('点炮胡');
    }
    if (badges.length === 0) {
      badges.push('平胡');
    }

    var voiceLabel = primaryTitle;
    if (primaryTitle === '自摸胡') voiceLabel = '自摸！';
    else if (primaryTitle === '胡牌') voiceLabel = '胡牌！';
    else if (ctx.isZimo && primaryTitle.indexOf('自摸') < 0 && primaryTitle.indexOf('天胡') < 0) {
      voiceLabel = primaryTitle + '！自摸！';
    } else {
      voiceLabel = primaryTitle + '！';
    }

    return {
      primaryTitle: primaryTitle,
      badges: badges,
      voiceLabel: voiceLabel
    };
  }

  /* ================= Advanced Ting (听牌) Detection ================= */
  function analyzeTing(hand, meldCount, visibleCounts) {
    var result = {};
    if (!hand || !hand.length) return result;
    visibleCounts = visibleCounts || {};
    meldCount = meldCount || 0;

    if (hand.length % 3 === 2) {
      // 14-tile equivalent: check discarding each unique non-WILD tile
      var checkedDiscards = {};
      for (var i = 0; i < hand.length; i++) {
        var dTile = hand[i];
        if (dTile === WILD || checkedDiscards[dTile]) continue;
        checkedDiscards[dTile] = true;

        var subHand = hand.slice();
        subHand.splice(i, 1);

        // Exact mathematical pruning: WILD (34) can stand in for any tile 0..33.
        // If subHand + WILD cannot win, NO tile 0..33 can possibly win either!
        if (!canWinWithTile(subHand, meldCount, WILD)) continue;

        var winTiles = [];
        for (var w = 0; w < 34; w++) {
          if (canWinWithTile(subHand, meldCount, w)) {
            var seen = visibleCounts[w] || 0;
            var remaining = Math.max(0, 4 - seen);
            winTiles.push({ tile: w, remaining: remaining, name: tileName(w) });
          }
        }
        var seenWild = visibleCounts[WILD] || 0;
        winTiles.push({ tile: WILD, remaining: Math.max(0, 4 - seenWild), name: tileName(WILD) });
        if (winTiles.length > 0) {
          result[dTile] = winTiles;
        }
      }
    } else if (hand.length % 3 === 1) {
      // 13-tile equivalent: WILD-first pruning avoids 34 unnecessary checks when not tenpai
      if (canWinWithTile(hand, meldCount, WILD)) {
        var waits = [];
        for (var w2 = 0; w2 < 34; w2++) {
          if (canWinWithTile(hand, meldCount, w2)) {
            var seen2 = visibleCounts[w2] || 0;
            var remaining2 = Math.max(0, 4 - seen2);
            waits.push({ tile: w2, remaining: remaining2, name: tileName(w2) });
          }
        }
        var seenWild2 = visibleCounts[WILD] || 0;
        waits.push({ tile: WILD, remaining: Math.max(0, 4 - seenWild2), name: tileName(WILD) });
        if (waits.length > 0) {
          result['current'] = waits;
        }
      }
    }
    return result;
  }

  /* ================= Chi (吃) Combinations (with 1 Wild "飞" support!) ================= */
  /**
   * Finds all valid Chi combinations for discardTile using either:
   * - 2 real tiles from hand (normal Chi, listed first)
   * - 1 real tile + 1 "飞" (WILD) from hand (Wild Chi, choosing which position "飞" fills!)
   * Note: Using 2 "飞" is NOT allowed per rules.
   * Each returned option is an object:
   *   { tiles: [t0, t1, t2], seq: [s0, s1, s2], remove: [r0, r1], usesWild: bool, wildAs: number|null, claimTile: number }
   */
  function findChiOptions(hand, discardTile) {
    if (!hand || discardTile < 0 || discardTile >= 27 || discardTile === WILD || isFlower(discardTile)) return [];
    var r = discardTile % 9;
    var count = {};
    var wildCount = 0;
    for (var i = 0; i < hand.length; i++) {
      if (hand[i] === WILD) wildCount++;
      else count[hand[i]] = (count[hand[i]] || 0) + 1;
    }

    var normalOpts = [];
    var wildOpts = [];

    // 3 possible 3-tile sequence windows containing discardTile
    var windows = [];
    if (r >= 2) windows.push([discardTile - 2, discardTile - 1, discardTile]);
    if (r >= 1 && r <= 7) windows.push([discardTile - 1, discardTile, discardTile + 1]);
    if (r <= 6) windows.push([discardTile, discardTile + 1, discardTile + 2]);

    for (var w = 0; w < windows.length; w++) {
      var seq = windows[w];
      // Identify the 2 partner tiles needed from hand (the ones !== discardTile)
      var partners = [];
      for (var k = 0; k < 3; k++) {
        if (seq[k] !== discardTile) partners.push(seq[k]);
      }
      var a = partners[0], b = partners[1];
      var hasA = (count[a] || 0) >= 1;
      var hasB = (count[b] || 0) >= 1;

      if (hasA && hasB) {
        // Normal Chi (strictly dominates wasting a wild for the exact same window)
        normalOpts.push({
          tiles: seq.slice(),
          seq: seq.slice(),
          remove: [a, b],
          usesWild: false,
          wildAs: null,
          claimTile: discardTile
        });
      } else if (wildCount >= 1) {
        if (hasA && !hasB) {
          // Use real `a` + WILD acting as `b`
          var tilesA = seq.map(function(x) { return x === b ? WILD : x; });
          wildOpts.push({
            tiles: tilesA,
            seq: seq.slice(),
            remove: [a, WILD],
            usesWild: true,
            wildAs: b,
            claimTile: discardTile
          });
        } else if (!hasA && hasB) {
          // Use real `b` + WILD acting as `a`
          var tilesB = seq.map(function(x) { return x === a ? WILD : x; });
          wildOpts.push({
            tiles: tilesB,
            seq: seq.slice(),
            remove: [b, WILD],
            usesWild: true,
            wildAs: a,
            claimTile: discardTile
          });
        }
      }
    }

    return normalOpts.concat(wildOpts);
  }

  /* ================= Peng (碰) Combinations (with 1 Wild "飞" support!) ================= */
  /**
   * Finds valid Peng option(s) for discardTile:
   * - If player holds >= 2 real copies of discardTile -> Normal Peng [T, T, T] (keeping 飞 in hand is strictly better)
   * - Else if player holds 1 real copy + >= 1 "飞" -> Wild Peng [T, T, 飞] (飞 acts as T)
   * Note: Using 2 "飞" without a real copy is NOT allowed per rules.
   */
  function findPengOptions(hand, discardTile) {
    if (!hand || discardTile < 0 || discardTile >= 34 || discardTile === WILD || isFlower(discardTile)) return [];
    var realCount = 0;
    var wildCount = 0;
    for (var i = 0; i < hand.length; i++) {
      if (hand[i] === discardTile) realCount++;
      else if (hand[i] === WILD) wildCount++;
    }
    if (realCount >= 2) {
      return [{
        tiles: [discardTile, discardTile, discardTile],
        remove: [discardTile, discardTile],
        usesWild: false,
        wildAs: null,
        claimTile: discardTile
      }];
    }
    if (realCount === 1 && wildCount >= 1) {
      return [{
        tiles: [discardTile, discardTile, WILD],
        remove: [discardTile, WILD],
        usesWild: true,
        wildAs: discardTile,
        claimTile: discardTile
      }];
    }
    return [];
  }

  /* ================= Kong (杠) Search (4 Real Identical Tiles Only) ================= */
  function findKongs(player) {
    var o = countsOf(player.hand);
    var res = [];
    // Concealed Kong (暗杠): 4 real identical tiles
    for (var t = 0; t < 34; t++) {
      if (o.c[t] === 4) res.push({ kind: 'concealed', tile: t });
    }
    // Added Kong (补杠): only on pure real Peng (not containing a wild!) + 4th real tile in hand
    for (var m = 0; m < player.melds.length; m++) {
      var md = player.melds[m];
      if (md.kind === 'pon' && !md.usesWild && md.tiles && md.tiles.length === 3 &&
          md.tiles[0] === md.tiles[1] && md.tiles[1] === md.tiles[2] && md.tiles[0] !== WILD &&
          o.c[md.tiles[0]] >= 1) {
        res.push({ kind: 'added', tile: md.tiles[0] });
      }
    }
    return res;
  }

  /* ================= Master AI Heuristics ================= */
  function liveLeftOf(tile, c, visibleCounts) {
    var seen = (visibleCounts && visibleCounts[tile] !== undefined) ? visibleCounts[tile] : (c ? (c[tile] || 0) : 0);
    return Math.max(0, 4 - seen);
  }

  function evalSuitRecursive(s, idx, baseTile, fullCounts, visibleCounts) {
    while (idx < 9 && s[idx] === 0) idx++;
    if (idx >= 9) return 0;

    var best = -1e9;
    var n = s[idx];
    var absTile = baseTile + idx;

    if (n >= 3) {
      s[idx] -= 3;
      var vTrip = 125 + evalSuitRecursive(s, idx, baseTile, fullCounts, visibleCounts);
      if (vTrip > best) best = vTrip;
      s[idx] += 3;
    }

    if (idx <= 6 && s[idx + 1] > 0 && s[idx + 2] > 0) {
      s[idx]--; s[idx + 1]--; s[idx + 2]--;
      var vSeq = 122 + evalSuitRecursive(s, idx, baseTile, fullCounts, visibleCounts);
      if (vSeq > best) best = vSeq;
      s[idx]++; s[idx + 1]++; s[idx + 2]++;
    }

    if (n >= 2) {
      var livePon = liveLeftOf(absTile, fullCounts, visibleCounts);
      s[idx] -= 2;
      var vPair = 42 + livePon * 4.0 + evalSuitRecursive(s, idx, baseTile, fullCounts, visibleCounts);
      if (vPair > best) best = vPair;
      s[idx] += 2;
    }

    if (idx <= 7 && s[idx + 1] > 0) {
      var liveAdj = 0;
      var baseAdj = 12;
      if (idx >= 1 && idx <= 6) {
        liveAdj = liveLeftOf(absTile - 1, fullCounts, visibleCounts) + liveLeftOf(absTile + 2, fullCounts, visibleCounts);
        baseAdj = 28;
      } else if (idx === 0) {
        liveAdj = liveLeftOf(absTile + 2, fullCounts, visibleCounts);
      } else {
        liveAdj = liveLeftOf(absTile - 1, fullCounts, visibleCounts);
      }
      var protVal = (liveAdj > 0) ? (baseAdj + liveAdj * 3.2) : 2;
      s[idx]--; s[idx + 1]--;
      var vAdj = protVal + evalSuitRecursive(s, idx, baseTile, fullCounts, visibleCounts);
      if (vAdj > best) best = vAdj;
      s[idx]++; s[idx + 1]++;
    }

    if (idx <= 6 && s[idx + 2] > 0) {
      var liveGap = liveLeftOf(absTile + 1, fullCounts, visibleCounts);
      var gapVal = (liveGap > 0) ? (15 + liveGap * 2.8) : 2;
      s[idx]--; s[idx + 2]--;
      var vGap = gapVal + evalSuitRecursive(s, idx, baseTile, fullCounts, visibleCounts);
      if (vGap > best) best = vGap;
      s[idx]++; s[idx + 2]++;
    }

    var centerBonus = (idx >= 2 && idx <= 6) ? 4.5 : ((idx === 1 || idx === 7) ? 2.5 : 0.8);
    var liveSelf = liveLeftOf(absTile, fullCounts, visibleCounts);
    s[idx]--;
    var vIso = centerBonus + liveSelf * 0.4 + evalSuitRecursive(s, idx, baseTile, fullCounts, visibleCounts);
    if (vIso > best) best = vIso;
    s[idx]++;

    return best;
  }

  function handValue(c, w, meldCount, visibleCounts) {
    var v = (w || 0) * 124 + (meldCount || 0) * 125;

    for (var suit = 0; suit < 3; suit++) {
      var base = suit * 9;
      var sArr = [
        c[base], c[base + 1], c[base + 2],
        c[base + 3], c[base + 4], c[base + 5],
        c[base + 6], c[base + 7], c[base + 8]
      ];
      v += evalSuitRecursive(sArr, 0, base, c, visibleCounts);
    }

    for (var h = 27; h < 34; h++) {
      var nh = c[h];
      if (!nh) continue;
      var liveH = liveLeftOf(h, c, visibleCounts);
      if (nh >= 3) {
        v += 126 + (nh - 3) * 15;
      } else if (nh === 2) {
        v += (liveH > 0) ? (48 + liveH * 7.5) : 28;
      } else {
        if (liveH === 0) v -= 14;
        else if (liveH === 1) v -= 8;
        else if (liveH === 2) v += 0.5;
        else v += 2.2;
      }
    }

    if (!meldCount) {
      var pairCount = 0;
      for (var t = 0; t < 34; t++) {
        if (c[t] >= 2) pairCount += Math.floor(c[t] / 2);
      }
      if (pairCount + (w || 0) >= 4) {
        v += (pairCount + (w || 0)) * 22;
      }
    }

    return v;
  }

  function buildEffectiveVisible(c, ctx) {
    var vis = {};
    var baseVis = (ctx && ctx.visibleCounts) ? ctx.visibleCounts : null;
    for (var t = 0; t <= 34; t++) {
      if (baseVis && baseVis[t] !== undefined) {
        vis[t] = baseVis[t];
      } else {
        vis[t] = (t < 34 && c) ? (c[t] || 0) : 0;
      }
    }
    return vis;
  }

  function tileSafetyAdjustment(tile, c, ctx) {
    var vis = (ctx && ctx.visibleCounts) ? ctx.visibleCounts : {};
    var discardedSet = (ctx && ctx.discardedSet) ? ctx.discardedSet : {};
    var wallRem = (ctx && ctx.wallRemaining !== undefined) ? ctx.wallRemaining : 70;
    var maxOppMelds = (ctx && ctx.maxOpponentMelds) ? ctx.maxOpponentMelds : 0;
    var isLateOrDanger = (wallRem < 48 || maxOppMelds >= 2);

    var seen = vis[tile] || (c ? c[tile] : 0) || 0;
    var adj = 0;

    if (tile >= 27 && tile < 34) {
      if (seen >= 3) adj += 22;
      else if (seen === 2) adj += 14;
      else if (seen === 1) adj += 5;
      if (discardedSet[tile]) adj += 5;
    } else if (tile < 27) {
      var r = tile % 9;
      if (r === 0 || r === 8) adj += 4;
      else if (r === 1 || r === 7) adj += 1.5;
      else if (isLateOrDanger) {
        if (discardedSet[tile]) adj += 6;
        else adj -= 7;
      }
    }
    return adj;
  }

  function evaluate13TileHand(c13, w, meldCount, vis) {
    var baseVal = handValue(c13, w, meldCount, vis);
    var ukeireBonus = 0;
    for (var d = 0; d < 34; d++) {
      var rem = Math.max(0, 4 - (vis[d] || 0));
      if (rem <= 0) continue;

      var relevant = c13[d] > 0;
      if (!relevant && d < 27) {
        var r = d % 9;
        if ((r > 0 && c13[d - 1] > 0) || (r < 8 && c13[d + 1] > 0) ||
            (r > 1 && c13[d - 2] > 0) || (r < 7 && c13[d + 2] > 0)) {
          relevant = true;
        }
      }
      if (!relevant) continue;

      c13[d]++;
      var nextVal = handValue(c13, w, meldCount, vis);
      c13[d]--;

      var gain = nextVal - baseVal;
      if (gain >= 22) {
        ukeireBonus += rem * (gain * 0.28);
      }
    }
    return baseVal + ukeireBonus;
  }

  function aiChooseDiscard(player, ctx) {
    var hand = player.hand || [];
    var meldCount = (player.melds && player.melds.length) ? player.melds.length : 0;
    var forbidden = (ctx && ctx.forbiddenDiscard !== undefined && ctx.forbiddenDiscard !== null)
      ? ctx.forbiddenDiscard
      : player.forbiddenDiscard;

    // Deadlock guard: if all non-wild tiles equal forbidden, lift forbidden for choice
    var nonWildTiles = hand.filter(function(x) { return x !== WILD; });
    var hasNonForbidden = nonWildTiles.some(function(x) { return x !== forbidden; });
    var effForbidden = hasNonForbidden ? forbidden : null;

    var o = countsOf(hand);
    var vis = buildEffectiveVisible(o.c, ctx);

    // Priority 1: Reach Ting with widest live waits
    var tingMap = analyzeTing(hand, meldCount, vis);
    var bestTingTile = null;
    var bestTingScore = -1e9;
    var tingKeys = Object.keys(tingMap);
    for (var k = 0; k < tingKeys.length; k++) {
      if (tingKeys[k] === 'current') continue;
      var dTile = parseInt(tingKeys[k], 10);
      if (isNaN(dTile) || dTile === WILD || dTile === effForbidden) continue;
      var waits = tingMap[dTile] || [];
      var totalRem = 0;
      for (var wIdx = 0; wIdx < waits.length; wIdx++) {
        totalRem += waits[wIdx].remaining;
      }
      var tingScore = totalRem * 120 + waits.length * 20 + tileSafetyAdjustment(dTile, o.c, ctx);
      if (tingScore > bestTingScore) {
        bestTingScore = tingScore;
        bestTingTile = dTile;
      }
    }
    if (bestTingTile !== null && bestTingScore > 0) {
      return bestTingTile;
    }

    // Priority 2: Maximize 13-tile structure + 1-step Ukeire + Safety (NEVER discard WILD)
    var best = null, bestScore = -1e9;
    var seen = {};
    for (var i = 0; i < hand.length; i++) {
      var t = hand[i];
      if (t === WILD || t === effForbidden || seen[t]) continue;
      seen[t] = 1;

      var c = o.c.slice();
      c[t]--;
      var evalScore = evaluate13TileHand(c, o.w, meldCount, vis);
      var safety = tileSafetyAdjustment(t, o.c, ctx);
      var totalScore = evalScore + safety;

      if (totalScore > bestScore) {
        bestScore = totalScore;
        best = t;
      }
    }

    if (best === null) {
      var fallback = nonWildTiles.filter(function(x) { return x !== effForbidden; });
      if (fallback.length > 0) best = fallback[fallback.length - 1];
      else if (nonWildTiles.length > 0) best = nonWildTiles[nonWildTiles.length - 1];
      else best = hand[hand.length - 1];
    }
    return best;
  }

  // Smart AI decision for Claims (胡 > 杠 > 碰 > 吃 > 过) including Wild Peng & Wild Chi awareness
  function aiDecideClaim(player, options, ctx) {
    if (!options) return { act: 'pass' };
    if (options.canHu) {
      return { act: 'hu' };
    }

    var hand = player.hand ? player.hand.slice() : [];
    var meldCount = (player.melds && player.melds.length) ? player.melds.length : 0;
    var o = countsOf(hand);
    var vis = buildEffectiveVisible(o.c, ctx);

    var curTing = analyzeTing(hand, meldCount, vis);
    var curWaits = curTing['current'] || [];
    var curTingRem = 0;
    for (var cw = 0; cw < curWaits.length; cw++) curTingRem += curWaits[cw].remaining;
    var curScore = evaluate13TileHand(o.c.slice(), o.w, meldCount, vis);

    // 1. Evaluate Gang (明杠)
    if (options.canGang) {
      if (curTingRem < 4) {
        return { act: 'gang' };
      }
    }

    function simulateClaimAfter(removeTiles, forbiddenTile) {
      var simHand = hand.slice();
      for (var r = 0; r < removeTiles.length; r++) {
        var idx = simHand.indexOf(removeTiles[r]);
        if (idx >= 0) simHand.splice(idx, 1);
      }
      var newMeldCount = meldCount + 1;
      var simPlayer = { hand: simHand, melds: new Array(newMeldCount), forbiddenDiscard: forbiddenTile };
      var simCtx = {};
      if (ctx) {
        for (var key in ctx) simCtx[key] = ctx[key];
      }
      simCtx.forbiddenDiscard = forbiddenTile;

      var bestDiscard = aiChooseDiscard(simPlayer, simCtx);
      var dIdx = simHand.indexOf(bestDiscard);
      if (dIdx >= 0) simHand.splice(dIdx, 1);

      var simO = countsOf(simHand);
      var simTing = analyzeTing(simHand, newMeldCount, vis);
      var simWaits = simTing['current'] || [];
      var simTingRem = 0;
      for (var sw = 0; sw < simWaits.length; sw++) simTingRem += simWaits[sw].remaining;
      var simScore = evaluate13TileHand(simO.c, simO.w, newMeldCount, vis);
      return {
        tingRem: simTingRem,
        score: simScore,
        discard: bestDiscard
      };
    }

    // 2. Evaluate Peng (碰 — normal or wild)
    if (options.canPeng) {
      var pengOpts = findPengOptions(hand, options.tile);
      if (pengOpts.length > 0) {
        var pOpt = pengOpts[0];
        var pengRes = simulateClaimAfter(pOpt.remove, null);
        if (pOpt.usesWild) {
          // Only spend a precious 飞 on Peng if it puts bot into strong Ting!
          if (curTingRem === 0 && pengRes.tingRem >= 4) {
            return { act: 'peng', meld: pOpt };
          }
          if (curTingRem > 0 && pengRes.tingRem >= curTingRem + 4) {
            return { act: 'peng', meld: pOpt };
          }
        } else {
          if (curTingRem > 0) {
            if (pengRes.tingRem > curTingRem) return { act: 'peng', meld: pOpt };
          } else {
            if (pengRes.tingRem > 0 || pengRes.score >= curScore + 12) return { act: 'peng', meld: pOpt };
          }
        }
      }
    }

    // 3. Evaluate Chi (吃 — normal or wild)
    if (options.canChi) {
      var chiOpts = findChiOptions(hand, options.tile);
      var bestChiOpt = null;
      var bestChiRes = null;
      for (var m = 0; m < chiOpts.length; m++) {
        var opt = chiOpts[m];
        var res = simulateClaimAfter(opt.remove, options.tile);
        // Penalize spending a wild unless entering strong Ting
        var wildPenalty = opt.usesWild ? 75 : 0;
        var metric = res.tingRem * 150 + res.score - wildPenalty;
        var bestMetric = bestChiRes ? (bestChiRes.tingRem * 150 + bestChiRes.score - (bestChiOpt.usesWild ? 75 : 0)) : -1e9;
        if (metric > bestMetric) {
          bestChiRes = res;
          bestChiOpt = opt;
        }
      }
      if (bestChiOpt && bestChiRes) {
        if (bestChiOpt.usesWild) {
          if (curTingRem === 0 && bestChiRes.tingRem >= 4) {
            return { act: 'chi', meld: bestChiOpt };
          }
          if (curTingRem > 0 && bestChiRes.tingRem >= curTingRem + 4) {
            return { act: 'chi', meld: bestChiOpt };
          }
        } else {
          if (curTingRem > 0) {
            if (bestChiRes.tingRem > curTingRem + 1) return { act: 'chi', meld: bestChiOpt };
          } else {
            if (bestChiRes.tingRem > 0 || bestChiRes.score >= curScore + 15) return { act: 'chi', meld: bestChiOpt };
          }
        }
      }
    }

    return { act: 'pass', couldHu: options.canHu };
  }

  window.MahjongEngine = {
    WILD: WILD,
    HONORS: HONORS,
    FLOWER_NAMES: FLOWER_NAMES,
    WINDS: WINDS,
    BOT_NAMES: BOT_NAMES,
    CN_NUM: CN_NUM,
    YAOJIU: YAOJIU,
    isFlower: isFlower,
    isWild: isWild,
    isHonor: isHonor,
    isSuit: isSuit,
    tileName: tileName,
    tileShortName: tileShortName,
    tileSuit: tileSuit,
    faceSVG: faceSVG,
    tileHTML: tileHTML,
    backHTML: backHTML,
    countsOf: countsOf,
    hasFourWilds: hasFourWilds,
    canWinHand: canWinHand,
    canWinWithTile: canWinWithTile,
    analyzeWinPatterns: analyzeWinPatterns,
    analyzeTing: analyzeTing,
    findChiOptions: findChiOptions,
    findPengOptions: findPengOptions,
    findKongs: findKongs,
    aiChooseDiscard: aiChooseDiscard,
    aiDecideClaim: aiDecideClaim
  };
})();
