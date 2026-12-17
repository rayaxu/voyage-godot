"""Replay only London's opening. Choose weak cards through the UI, never set the result."""
from jp_campaign_runs import prepare,play
from jp_gap_results import matthew
from pathlib import Path
import sys

def run(folder,godot):
    for n in range(5):
        dest=folder/str(n)
        prepare(dest)
        f=dest/'joao_full_campaign_bot_qa.gd'
        s=f.read_text('utf8')
        i=s.index('func _play_card(')
        j=s.index('func _play_naval()',i)
        part=s[i:j].replace('if score > best:', 'if choice<0 or score < best:')
        assert 'score < best' in part
        f.write_text(s[:i]+part+s[j:],encoding='utf8')
        f=dest/'otto_full_campaign_bot_qa.gd'
        s=f.read_text('utf8')
        i=s.index('var reached := await _play_campaign()')
        j=s.index('func _watchdog()',i)
        s=s[:i]+'''var joined := await _opening()
	print("JOINED ",joined," failures ",failures)
	quit(int(not joined or failures>0))

'''+s[j:]
        f.write_text(s,encoding='utf8')
        if not play(dest,godot,'otto',opening=True):
            raise RuntimeError('Opening replay failed')
        path=dest/'otto.txt'
        lines=path.read_text('utf8')
        assert 'JOINED true failures 0' in lines and 'ERROR:' not in lines
        if 'Matthew duel loss' in lines:
            print(path,matthew(path),flush=True)
            return
    raise RuntimeError("No loss in five London openings")

if __name__=='__main__':
    run(Path(sys.argv[1]).resolve(),Path(sys.argv[2]).resolve())
