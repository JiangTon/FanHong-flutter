/// 番茄网页版字体反爬解码表。
///
/// 排行等接口返回的书名、作者、简介里，常用字会被替换成私有区字符（U+E3E8 起），
/// 网页靠自定义字体把它们画成正常汉字。这里按码位顺序列出对应的真实字符。
library;

const int _start = 0xE3E8;

const String _charset = 'D在主特家军然表场4要只v和_6别还g现儿岁__此象月3出战工相o男直失世F都平文什VO将真T那当_会立些u是十张学气大'
    '爱两命全后东性通被1它乐接而感车山公了常以何可话先pi叫轻_士w着变尔快l个说少色里安花远7难师放t报认面道S_克地度I'
    '好机U民写把万同水新没书电吃像斯5为y白几日教看但第加候作上拉住有法r事应位利你声身国问马女他_比父xA_NsX边美对所'
    '金活回意到z从j知又内因点Q三定8Rb正或夫向德听更_得告并本_过记_让打f人就者去原满体做经K走如孩cG给使物_最笑部'
    '_员等受k行一条果动光门头见往自解成处天能于名其发总母的死手入路进心来h时力多开已许d至由很界n小与_想代么分生口再妈望'
    '次西风种带__实情才这_E我神格长觉间年眼无不亲关结0友信下却重己老2音字m呢明之前高PB目太e9起_她也W用方子英每理'
    '便四数期中C外样a海们任';

String decodeFontText(String text) {
  final table = _charset.runes.toList();
  final out = StringBuffer();
  for (final rune in text.runes) {
    if (rune < _start) {
      out.writeCharCode(rune);
      continue;
    }
    final idx = rune - _start;
    if (idx < table.length) {
      final c = table[idx];
      out.writeCharCode(c == 0x5F /* _ */ ? rune : c);
    } else {
      out.writeCharCode(rune);
    }
  }
  return out.toString();
}
