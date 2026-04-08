from pathlib import Path

import pandas as pd


def main() -> None:
    base_dir = Path(__file__).resolve().parent
    us_path = base_dir / 'essential_costs_us.csv'
    uk_path = base_dir / 'uk_essential_costs.csv'
    output_path = base_dir / 'essential_costs.csv'

    us_df = pd.read_csv(us_path)
    uk_df = pd.read_csv(uk_path)

    uk_df['Base_Healthcare_Annual'] = 250

    us_region_mapping = {
        'Harris County, TX': 'Texas',
        'Los Angeles County, CA': 'California',
        'New York County, NY': 'New York',
        'Miami-Dade County, FL': 'Florida',
    }
    us_df['Region'] = us_df['Region'].map(us_region_mapping).fillna(us_df['Region'])

    merged_df = pd.concat([us_df, uk_df], ignore_index=True)

    numeric_cols = [
        'Base_Housing_Annual',
        'Base_Food_Annual',
        'Base_Transport_Annual',
        'Base_Healthcare_Annual',
    ]
    for column_name in numeric_cols:
        merged_df[column_name] = merged_df[column_name].round().astype(int)

    merged_df = merged_df[
        [
            'Country',
            'Region',
            'Base_Housing_Annual',
            'Base_Food_Annual',
            'Base_Transport_Annual',
            'Base_Healthcare_Annual',
        ]
    ]

    merged_df.to_csv(output_path, index=False)
    print(f'Master CSV saved: {output_path}')


if __name__ == '__main__':
    main()
