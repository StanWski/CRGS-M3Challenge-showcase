import re
from pathlib import Path

import pandas as pd


def _parse_rate(rate_cell: str) -> float:
    if rate_cell.lower() == 'none' or 'capital gains' in rate_cell.lower():
        return 0.0

    try:
        return float(rate_cell)
    except ValueError:
        numbers = re.findall(r'\d+\.?\d*', rate_cell)
        return float(numbers[0]) if numbers else 0.0


def _collect_rates(df: pd.DataFrame) -> dict[str, list[float]]:
    rates_by_state: dict[str, list[float]] = {}
    current_state = None

    for _, row in df.iterrows():
        state_cell = str(row.iloc[0]).strip()
        rate_cell = str(row.iloc[1]).strip()

        if state_cell and state_cell != 'nan' and not state_cell.startswith('('):
            current_state = re.sub(r'\(.*?\)', '', state_cell).strip().strip('.')
            if current_state == 'State':
                current_state = None
            elif current_state == 'D.C':
                current_state = 'District of Columbia'

        if current_state and rate_cell and rate_cell != 'nan':
            rates_by_state.setdefault(current_state, []).append(_parse_rate(rate_cell))

    return rates_by_state


def main() -> None:
    project_root = Path(__file__).resolve().parents[2]
    input_path = project_root / 'Q1' / '2026-State-Individual-Income-Tax-Rates-Brackets.xlsx'
    output_path = project_root / 'Q1' / 'data' / 'tax_rates.csv'

    df = pd.read_excel(input_path)
    rates_dict = _collect_rates(df)

    final_data = []

    state_map = {
        'Ala': 'Alabama', 'Alaska': 'Alaska', 'Ariz': 'Arizona', 'Ark': 'Arkansas',
        'Calif': 'California', 'Colo': 'Colorado', 'Conn': 'Connecticut', 'Del': 'Delaware',
        'Fla': 'Florida', 'Ga': 'Georgia', 'Hawaii': 'Hawaii', 'Idaho': 'Idaho',
        'Ill': 'Illinois', 'Ind': 'Indiana', 'Iowa': 'Iowa', 'Kans': 'Kansas',
        'Ky': 'Kentucky', 'La': 'Louisiana', 'Maine': 'Maine', 'Md': 'Maryland',
        'Mass': 'Massachusetts', 'Mich': 'Michigan', 'Minn': 'Minnesota', 'Miss': 'Mississippi',
        'Mo': 'Missouri', 'Mont': 'Montana', 'Nebr': 'Nebraska', 'Nev': 'Nevada',
        'N.H': 'New Hampshire', 'N.J': 'New Jersey', 'N.M': 'New Mexico', 'N.Y': 'New York',
        'N.C': 'North Carolina', 'N.D': 'North Dakota', 'Ohio': 'Ohio', 'Okla': 'Oklahoma',
        'Ore': 'Oregon', 'Pa': 'Pennsylvania', 'R.I': 'Rhode Island', 'S.C': 'South Carolina',
        'S.D': 'South Dakota', 'Tenn': 'Tennessee', 'Tex': 'Texas', 'Utah': 'Utah',
        'Vt': 'Vermont', 'Va': 'Virginia', 'Wash': 'Washington', 'W.Va': 'West Virginia',
        'Wis': 'Wisconsin', 'Wyo': 'Wyoming', 'District of Columbia': 'District of Columbia',
    }

    for raw_state, rates in rates_dict.items():
        if not rates:
            continue

        max_rate = max(rates)
        if max_rate > 1.0:
            max_rate = max_rate / 100.0

        state_name = state_map.get(raw_state, raw_state)
        final_data.append(
            {
                'Country': 'US',
                'Region': state_name,
                'Effective_State_Tax_Rate': round(max_rate, 5),
            }
        )

    for region in ['England', 'Scotland', 'Wales']:
        final_data.append(
            {
                'Country': 'UK',
                'Region': region,
                'Effective_State_Tax_Rate': 0.0,
            }
        )

    output_path.parent.mkdir(parents=True, exist_ok=True)
    pd.DataFrame(final_data).to_csv(output_path, index=False, float_format='%.4f')
    print(f'Wrote tax rates to: {output_path}')


if __name__ == '__main__':
    main()
