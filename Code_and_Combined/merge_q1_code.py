from pathlib import Path


FILES_TO_INCLUDE = [
    'Q1/apply_oecd_scale.m',
    'Q1/calculate_essentials.m',
    'Q1/calculate_taxes.m',
    'Q1/simulate_monthly_shocks.m',
    'Q1/main_Q1_monthly.m',
    'Q1/run_sensitivity_analysis.m',
    'Q1/Q1_Visualization_Pipeline.m',
]
OUTPUT_FILENAME = 'Q1_Combined_Code.m'


def main() -> None:
    script_dir = Path(__file__).resolve().parent
    repo_root = script_dir.parent
    output_path = script_dir / OUTPUT_FILENAME

    with output_path.open('w', encoding='utf-8') as output_file:
        output_file.write('%% Q1 Project Codebase\n\n')

        for relative_path in FILES_TO_INCLUDE:
            file_path = repo_root / relative_path
            if file_path.is_file():
                print(f'Adding {relative_path}...')
                output_file.write(f"%% {'=' * 60}\n")
                output_file.write(f'%% FILE: {file_path.name}\n')
                output_file.write(f"%% {'=' * 60}\n\n")
                output_file.write(file_path.read_text(encoding='utf-8'))
                output_file.write('\n\n')
            else:
                print(f'Warning: missing file {relative_path}')

    print('\nDone.')
    print(f'Created: {output_path}')


if __name__ == '__main__':
    main()
