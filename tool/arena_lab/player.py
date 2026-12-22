"""Local constrained player. No network or repository access during inference."""
import json
import os
import sys
from llama_cpp import Llama, LlamaGrammar

styles = [
    'You are in a hurry and usually pick the first reasonable move.',
    'You like football but are new to card games. You focus on player power.',
    'You collect rare cards. Prefer premium tiers even over power.',
    'You like to experiment and try using energy whenever possible.',
    'You always try to save energy for later rounds.',
    'You play cautiously and prefer defensive options.',
    'You prefer fast attacking moves and taking risks.',
    'You read the coach very carefully and follow the instructions.',
    'You are competitive. Try to win this round by the biggest margin.',
    'You prefer cheap underdogs and saving your strongest players.',
]
def prompt(obs):
    return (f"<|im_start|>system\nPlay a Turkish football card game as a new player. "
            f"{styles[obs['profile']]} Choose one of the offered moves. "
            "Choose a different move if the previous one failed. "
            "Output the letter only.<|im_end|>\n<|im_start|>user\n"
            + obs['screen'] + "\n" + "\n".join(obs['moves'])
            + "\n" + obs['feedback'] + "<|im_end|>\n<|im_start|>assistant\n")

def main():
    engine = Llama(model_path=os.environ['ARENA_MODEL'], n_ctx=1024,
                   n_threads=min(4,os.cpu_count() or 2),n_batch=512, verbose=False)
    print('READY',flush=True)
    for line in sys.stdin:
        obs=json.loads(line)
        letters='ABCDEFGHIJKLMNOPQRSTUVWXYZ'[:len(obs['moves'])]
        if not letters or len(letters)!=len(obs['moves']):
            raise ValueError("action count")
        grammar=LlamaGrammar.from_string(f'root ::= [{letters}]',verbose=False)
        engine.reset()
        result=engine(prompt(obs),temperature=0.72,top_p=0.94,seed=obs['seed'],
                      max_tokens=2,grammar=grammar,echo=False)
        pick=result['choices'][0]['text'].strip()
        if len(pick)!=1 or pick not in letters:
            raise ValueError('invalid choice')
        print(json.dumps({'pick':letters.index(pick)}),flush=True)

if __name__=='__main__':
    main()
