"""Replay the first game's main variation in the enclosing Awesome Shell."""
import base64
import json
import os
from pathlib import Path
import sys

base = Path(__file__).resolve().parent
if not (base / 'vendor').exists():
    base = base.parent
sys.path.insert(0, str(base / 'vendor' / 'sgfmill-1.1.1-py3-none-any.whl'))
from sgfmill import boards, sgf


def replay(data):
    game = sgf.Sgf_game.from_bytes(data)
    root = game.get_root()
    if root.has_property('GM') and root.get_raw('GM') != b'1':
        raise ValueError('仅支持围棋 SGF')
    size = game.get_size()
    if not 2 <= size <= 25:
        raise ValueError('棋盘须为 2 至 25 路')
    board = boards.Board(size)
    frames = [['.' * (size * size), None, None]]
    for node in game.get_main_sequence():
        setup = node.has_setup_stones()
        if setup and not board.apply_setup(*node.get_setup_stones()):
            raise ValueError('摆子局面无气')
        color, point = node.get_move()
        if color:
            if len(frames) > 4096:
                raise ValueError('超过 4096 手')
            last = None
            if point is not None:
                row, col = point
                try:
                    board.play(row, col, color)
                except ValueError:
                    raise ValueError(f'第 {len(frames)} 手已有棋子')
                last = (size - 1 - row) * size + col
            frames.append(['', last, color])
        if setup or color:
            frames[-1][0] = ''.join(board.get(y, x) or '.'
                                    for y in reversed(range(size)) for x in range(size))
    return dict(size=size, frames=frames)


def main():
    if len(sys.argv) != 2:
        sys.exit('用法：sgf "文件路径.sgf" 或 sgf --pop')
    if not (sys.stdin.isatty() and sys.stdout.isatty() and os.getenv('AWESOME_NONCE')
            and os.tcgetpgrp(0) == os.getpid()):
        sys.exit('sgf 需要在 Awesome Shell 前台直接运行')
    if sys.argv[1] == '--pop':
        sys.stdout.write(f"\033]779;{os.environ['AWESOME_NONCE']}:pop\a")
        return
    path = Path(sys.argv[1]).expanduser()
    if not path.is_file():
        sys.exit(f'sgf: 找不到文件 {path}')
    with path.open('rb') as file:
        data = file.read(4*1024*1024+1)
    if len(data) > 4*1024*1024:
        sys.exit('sgf: 文件超过 4 MiB')
    game = replay(data)
    game['name'] = path.name
    # Real newlines are part of scrollback. The following marker anchors the
    # widget relative to the next prompt, even when the command ran at the bottom.
    game['rows'] = max(17, min(29, os.get_terminal_size(1).lines - 7))
    payload = base64.b64encode(json.dumps(game, separators=(',', ':')).encode()).decode()
    prefix = f"\033]779;{os.environ['AWESOME_NONCE']}:"
    sys.stdout.write('\n' * game['rows'] + prefix + payload + '\a')


if __name__ == '__main__':
    try:
        main()
    except KeyboardInterrupt:
        pass
    except Exception as error:
        sys.exit(f'sgf: {error or "无效棋谱"}')
