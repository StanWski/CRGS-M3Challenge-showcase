import subprocess
import sys
from pathlib import Path


def ensure_pygments():
    try:
        import pygments  # noqa: F401
    except ImportError:
        print('Installing Pygments for syntax highlighting...')
        subprocess.check_call([sys.executable, '-m', 'pip', 'install', 'pygments'])


def main() -> None:
    ensure_pygments()

    from pygments import highlight
    from pygments.formatters import HtmlFormatter
    from pygments.lexers import get_lexer_by_name

    script_dir = Path(__file__).resolve().parent
    repo_root = script_dir.parent
    files_to_include = [
        'Q3/gap_dynamics.m',
        'Q3/calculate_RBM.m',
        'Q3/MAIN_Q3.m',
        'Q3/sensitivity_analysis_Q3.m',
    ]

    formatter = HtmlFormatter(style='vs', noclasses=True, wrapcode=True)
    lexer = get_lexer_by_name('matlab')

    html_content = ["<html><body style='font-family: Consolas, monospace;'>"]
    html_content.append("<h1 style='font-family: sans-serif;'>Q3 Project Codebase</h1>")

    for relative_path in files_to_include:
        file_path = repo_root / relative_path
        if file_path.is_file():
            print(f'Adding {relative_path}...')
            code = file_path.read_text(encoding='utf-8')
            html_content.append(
                "<h2 style='font-family: sans-serif; margin-top: 30px; padding: 5px; background-color: #f0f0f0;'>"
                f'{file_path.name}</h2>'
            )
            html_content.append(highlight(code, lexer, formatter))
        else:
            print(f'Warning: missing file {relative_path}')

    html_content.append('</body></html>')

    output_path = script_dir / 'Q3_Combined_Code.html'
    output_path.write_text(''.join(html_content), encoding='utf-8')
    print(f'Created: {output_path}')


if __name__ == '__main__':
    main()
