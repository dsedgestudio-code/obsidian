const int _a = 3;
const int _b = 4;

String pick(int t) => switch (t) {
      0 => 'zero',
      _a => 'A',
      _b => 'B',
      _ => 'fallback',
    };

void main() {
  print('${pick(0)} ${pick(3)} ${pick(4)} ${pick(9)}');
}
