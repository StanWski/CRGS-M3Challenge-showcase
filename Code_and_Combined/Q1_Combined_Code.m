%% Q1 Project Codebase

%% ============================================================
%% FILE: apply_oecd_scale.m
%% ============================================================

function Individual_Essentials = apply_oecd_scale(base_essentials, adults, children)
% APPLY_OECD_SCALE Converts base single-adult essential costs to an
% individual's share of total household costs using the OECD-modified scale.
%
%   EQ = 1.0 + 0.5 * (adults - 1) + 0.3 * children
%   Total_Household = base_essentials * EQ
%   Individual_Essentials = Total_Household / adults
%
% Inputs:
%   base_essentials      : Baseline essential costs for a single adult (numeric)
%   adults               : Number of adults in the household (numeric, min 1)
%   children             : Number of dependents in the household (numeric)
%
% Outputs:
%   Individual_Essentials: Individual portion of the essential costs

    % Guard against invalid household counts.
    adults = max(1, adults);
    
    % Calculate OECD-modified equivalence scale factor (EQ)
    equivalence_factor = 1.0 + 0.5 * (adults - 1) + 0.3 * children;
    
    total_household_costs = base_essentials * equivalence_factor;
    Individual_Essentials = total_household_costs / adults;
end


%% ============================================================
%% FILE: calculate_essentials.m
%% ============================================================

function base_essentials = calculate_essentials(persona, cost_data)
% CALCULATE_ESSENTIALS Estimates baseline single-adult essential costs via table
% lookups from empirical cost data.
%
% Inputs:
%   persona   : Struct with fields (Salary, Age, Country, Region, Adults, Children)
%   cost_data : MATLAB table loaded from essential_costs.csv 
%
% Output:
%   base_essentials : Baseline essential costs for a single adult.

    % Filter the cost_data table to match the persona.Country and persona.Region
    is_cc = strcmpi(string(cost_data.Country), string(persona.Country));
    is_rr = strcmpi(string(cost_data.Region), string(persona.Region));
    
    match_row = cost_data(is_cc & is_rr, :);
    
    if isempty(match_row)
        error('calculate_essentials:NotFound', ...
            'Could not find matching cost data for Country: %s, Region: %s', ...
            persona.Country, persona.Region);
    end
    
    % If there are multiple matches, take the first one
    match_row = match_row(1, :);
    
    % Extract the annual base costs
    base_housing = match_row.Base_Housing_Annual;
    base_food = match_row.Base_Food_Annual;
    base_transport = match_row.Base_Transport_Annual;
    base_healthcare = match_row.Base_Healthcare_Annual;
    
    % Healthcare Age Scaling:
    % If persona.Age > 65 and Country == 'US', multiply Base_Healthcare by 2.5
    if persona.Age > 65 && strcmpi(persona.Country, 'US')
        base_healthcare = base_healthcare * 2.5;
    end
    
    % Compute Utility Cost using a sinusoidal model peaking in winter (January, month 1)
    % Assume average annual utility is base rate, shifting with cosine
    months = 1:12;
    if strcmpi(persona.Country, 'US')
        annual_avg_utility = 2400; % Average utility cost per year ($200/month)
        annual_amp_utility = 1200; % Swing amplitude (+/- $100/month difference in winter/summer)
    else
        annual_avg_utility = 1800; % Average utility cost per year (£150/month)
        annual_amp_utility = 900;  % Swing amplitude (+/- £75/month difference)
    end
    
    % Annualized utility modeled sinusoidally. Peak in Month 1 (January, winter heating).
    annualized_utility = annual_avg_utility + annual_amp_utility * cos(2 * pi * (months - 1) / 12);
    
    % Compute Total Base Essentials for a Single Adult (Now a 1x12 array across months)
    base_essentials = base_housing + base_food + base_transport + base_healthcare + annualized_utility;
end


%% ============================================================
%% FILE: calculate_taxes.m
%% ============================================================

function Net_Income = calculate_taxes(persona)
% CALCULATE_TAXES Computes exact post-tax net income based on 
% 2024 U.S. and U.K. statutory tax brackets.
%
% Inputs:
%   persona : Struct containing demographic and gross salary data
%             (Salary, Age, Country, Region, Adults, Children)
%
% Outputs:
%   Net_Income : Final post-tax Net Income

    % Initialize Gross Salary
    Salary = persona.Salary;
    Country = persona.Country;
    
    if strcmpi(Country, 'US')
        % --- US Tax Calculation ---
        
        % 1. Standard Deduction
        if persona.Adults > 1
            std_deduction = 29200; % Married standard deduction
        else
            std_deduction = 14600; % Single standard deduction
        end
        
        taxable_income = max(Salary - std_deduction, 0);
        
        % 2. 2024 Progressive Marginal Tax Brackets
        % Hardcoded the 10%, 12%, 22%, 24%, 32%, 35%, 37% brackets
        if persona.Adults > 1
            % Married Filing Jointly limits
            brackets = [23200, 94300, 201050, 383900, 487450, 760400, inf];
        else
            % Single limits
            brackets = [11600, 47150, 100525, 191950, 243725, 609350, inf];
        end
        rates = [0.10, 0.12, 0.22, 0.24, 0.32, 0.35, 0.37];
        
        federal_tax = 0;
        prev_limit = 0;
        for i = 1:length(rates)
            if taxable_income > prev_limit
                taxable_in_bracket = min(taxable_income, brackets(i)) - prev_limit;
                federal_tax = federal_tax + (taxable_in_bracket * rates(i));
                prev_limit = brackets(i);
            else
                break;
            end
        end
        
        % 3. FICA (Payroll Tax)
        ss_tax = min(Salary, 168600) * 0.062; % Social Security
        medicare_tax = Salary * 0.0145;       % Medicare
        fica_tax = ss_tax + medicare_tax;
        
        % 4. State Tax
        % Look up in us_state_taxes.csv / tax_rates.csv
        state_tax = 0;
        
        persistent state_data;
        if isempty(state_data)
            project_root = fileparts(fileparts(mfilename('fullpath')));
            tax_file = fullfile(project_root, 'Q1', 'data', 'tax_rates.csv');
            if isfile(tax_file)
                state_data = readtable(tax_file, 'VariableNamingRule', 'preserve');
            else
                error('calculate_taxes:MissingData', 'Missing required file: %s', tax_file);
            end
        end
        
        % Try to find region match
        is_rr = strcmpi(string(state_data.Region), string(persona.Region));
        if any(is_rr)
            match_row = state_data(is_rr, :);
            effective_rate = match_row.Effective_State_Tax_Rate(1);
            state_tax = Salary * effective_rate;
        end
        
        % Net Income US
        Net_Income = Salary - (federal_tax + fica_tax + state_tax);
        
    elseif strcmpi(Country, 'UK')
        % --- UK Tax Calculation ---
        
        % 1. Personal Allowance
        % Reduce by £1 for every £2 earned over £100,000
        reduction = max(0, (Salary - 100000) / 2);
        pa = max(0, 12570 - reduction);
        
        taxable_income = max(Salary - pa, 0);
        
        % 2. Income Tax Brackets (2024/25)
        if strcmpi(persona.Region, 'Scotland')
            % Scotland 2024-25 Income Tax (taxable income ranges)
            % Starter: 19% on £1 - £2,297
            % Basic: 20% on £2,298 - £13,991
            % Intermediate: 21% on £13,992 - £31,092
            % Higher: 42% on £31,093 - £62,430
            % Advanced: 45% on £62,431 - £125,140
            % Top: 48% over £125,140
            limits = [2297, 13991, 31092, 62430, 125140, inf];
            rates  = [0.19, 0.20, 0.21, 0.42, 0.45, 0.48];
        else
            % Rest of UK (England, Wales, NI) 2024-25 Income Tax
            % Basic: 20% on £1 - £37,700
            % Higher: 40% on £37,701 - £125,140
            % Additional: 45% over £125,140
            limits = [37700, 125140, inf];
            rates  = [0.20, 0.40, 0.45];
        end
        
        income_tax = 0;
        prev_limit = 0;
        for i = 1:length(rates)
            if taxable_income > prev_limit
                taxable_in_bracket = min(taxable_income, limits(i)) - prev_limit;
                income_tax = income_tax + (taxable_in_bracket * rates(i));
                prev_limit = limits(i);
            else
                break;
            end
        end
        
        % 3. National Insurance (Class 1)
        % 0% up to £12,570; 8% between £12,570 and £50,270; 2% above £50,270
        ni_8 = 0.08 * max(0, min(Salary, 50270) - 12570);
        ni_2 = 0.02 * max(0, Salary - 50270);
        
        NI = ni_8 + ni_2;
        
        % Net Income UK
        Net_Income = Salary - (income_tax + NI);
        
    else
        error('calculate_taxes:UnknownCountry', ...
            'Country "%s" not supported.', Country);
    end

end

%% ============================================================
%% FILE: simulate_monthly_shocks.m
%% ============================================================

function results = simulate_monthly_shocks(monthly_disposable_income, age, country, adults, children, num_sims)
% SIMULATE_MONTHLY_SHOCKS Simulates the impact of random financial shocks 
% using a Frequency-Severity actuarial framework.
%
% Inputs:
%   monthly_disposable_income - Baseline monthly disposable income
%   age                       - Age of the primary earner
%   country                   - Country of residence ('US' or 'UK')
%   adults                    - Number of adults in the household
%   children                  - Number of children in the household
%   num_sims                  - (Optional) Number of simulations to run. Default: 10000.
%
% Outputs:
%   results.Base_Monthly_Income        - Deterministic monthly disposable income
%   results.Median_Monthly_Income      - Median of simulated monthly incomes
%   results.Worst_5th_Percentile_Month - 5th percentile of simulated monthly incomes
%   results.Prob_of_Debt_Percent       - Percentage of simulations resulting in debt

    % Set default number of simulations if not provided
    if nargin < 6 || isempty(num_sims)
        num_sims = 10000;
    end

    %% Step A: Determine Severity Parameters (Log-Normal Distribution)
    country = upper(country); % Ensure case-insensitivity
    if strcmp(country, 'US')
        mu = 7.6;
        sigma = 0.8;
    elseif strcmp(country, 'UK')
        mu = 6.48;
        sigma = 0.75;
    else
        error('Invalid country. Must be ''US'' or ''UK''.');
    end

    %% Step B: Determine Frequency Parameter (Poisson Distribution)
    base_lambda_monthly = 0.0763;
    
    % Calculate age_mod
    if age > 40
        age_mod = 1.2;
    else
        age_mod = 1.0;
    end
    
    % Calculate size_mod
    size_mod = 1.0 + 0.2 * ((adults + children) - 1);
    
    % Final monthly lambda
    lambda_monthly = base_lambda_monthly * age_mod * size_mod;

    %% Step C: The Monte Carlo Simulation (Vectorized for Speed)
    simulated_monthly_incomes = zeros(num_sims, 1);
    
    % Generate the number of emergency events for all universes at once
    N = poissrnd(lambda_monthly, num_sims, 1);
    
    for i = 1:num_sims
        if N(i) == 0
            shock_cost = 0;
        elseif N(i) > 0
            % Draw N(i) random samples from Log-Normal and sum them
            shock_cost = sum(lognrnd(mu, sigma, N(i), 1));
        end
        simulated_monthly_incomes(i) = monthly_disposable_income - shock_cost;
    end

    %% Step D: Return Risk Metrics
    % Package summary metrics.
    results.Base_Monthly_Income = monthly_disposable_income;
    results.Median_Monthly_Income = median(simulated_monthly_incomes);
    results.Worst_5th_Percentile_Month = prctile(simulated_monthly_incomes, 5);
    
    % Calculate probability of debt as a percentage
    prob_debt = sum(simulated_monthly_incomes < 0) / num_sims;
    results.Prob_of_Debt_Percent = prob_debt * 100;

end


%% ============================================================
%% FILE: main_Q1_monthly.m
%% ============================================================

function main_Q1_monthly()
    % Main entry point for the Q1 deterministic + stochastic disposable income model.
    project_root = fileparts(fileparts(mfilename('fullpath')));
    cost_file = fullfile(project_root, 'Q1', 'data', 'essential_costs.csv');

    if ~isfile(cost_file)
        error('main_Q1_monthly:MissingFile', 'Missing required file: %s', cost_file);
    end

    cost_data = readtable(cost_file, 'VariableNamingRule', 'preserve');

    % 2. Define the Demonstration Personas
    personas = struct(...
        'Description', { ...
            'Young Single, TX (US)', ...
            'Young Single, CA (US)', ...
            'Mid-Career Single, NY (US)', ...
            'Mid-Career Family, NY (US)', ...
            'Pre-Retiree, FL (US)', ...
            'Young Single, England (UK)', ...
            'Mid-Career Family, Scotland (UK)', ...
            'Pensioner, Wales (UK)' ...
        }, ...
        'Salary',   {35000, 35000, 120000, 120000, 65000,  35000,   65000,    25000}, ...
        'Age',      {   24,    24,     40,     40,    62,     28,      45,       72}, ...
        'Country',  { 'US',  'US',   'US',   'US',  'US',   'UK',    'UK',     'UK'}, ...
        'Region',   {'Texas', 'California', 'New York', 'New York', 'Florida', 'England', 'Scotland', 'Wales'}, ...
        'Adults',   {    1,     1,      1,      2,     2,      1,       2,        1}, ...
        'Children', {    0,     0,      0,      2,     0,      0,       2,        0} ...
    );

    % Pre-allocate cell array for the final table data
    num_personas = numel(personas);
    results = cell(num_personas, 6);
    
    % Additional setup for shock probability graphs
    % We will save metrics for plotting at the end
    prob_debts = zeros(num_personas, 1);
    median_dis = zeros(num_personas, 1);
    worst_5ths = zeros(num_personas, 1);
    labels = cell(num_personas, 1);

    % 3) Plot baseline monthly disposable income
    figure('Name', 'Monthly Disposable Income With Shocks', 'Position', [100, 100, 1000, 600]);
    hold on;
    colors = lines(num_personas);
    months = 1:12;

    % 4) Compute deterministic and stochastic metrics per persona
    for i = 1:num_personas
        p = personas(i);
        
        % Module A: Calculate exact post-tax net income (Annual)
        annual_net_income = calculate_taxes(p);
        
        % Module B: Estimate baseline single-adult essential costs (Annual)
        annual_base_essentials = calculate_essentials(p, cost_data);
        
        % Module C: Convert baseline single-adult costs to individual's share of household costs (Annual)
        annual_indiv_essentials = apply_oecd_scale(annual_base_essentials, p.Adults, p.Children);
        
        % Convert Annual to Monthly
        monthly_net_income = annual_net_income / 12;
        monthly_indiv_essentials = annual_indiv_essentials / 12; % Now a 1x12 array
        
        % Module D: Final monthly disposable income
        % Disposable income over 12 months (Varies due to utility costs)
        monthly_di = max(monthly_net_income - monthly_indiv_essentials, 0);
        
        % Total disposable income over 12 months (without shocks)
        total_12_month_di = sum(monthly_di);
        
        avg_monthly_di = mean(monthly_di);
        
        % Module E: Apply Monte Carlo simulated shocks to average monthly disposable income
        shock_results = simulate_monthly_shocks(avg_monthly_di, p.Age, p.Country, p.Adults, p.Children, 10000);

        % Plot the monthly series for this persona
        % (Optional: We plot the baseline over 12 months)
        plot(months, monthly_di, '-o', 'LineWidth', 2, 'Color', colors(i,:), ...
             'DisplayName', p.Description);
        
        % Store structured results including shock simulation metrics
        results{i, 1} = string(p.Description);
        results{i, 2} = avg_monthly_di;
        results{i, 3} = total_12_month_di;
        results{i, 4} = shock_results.Median_Monthly_Income;
        results{i, 5} = shock_results.Worst_5th_Percentile_Month;
        results{i, 6} = shock_results.Prob_of_Debt_Percent;
        
        % Collect array metrics for plotting after loop
        labels{i} = p.Description;
        prob_debts(i) = shock_results.Prob_of_Debt_Percent;
        median_dis(i) = shock_results.Median_Monthly_Income;
        worst_5ths(i) = shock_results.Worst_5th_Percentile_Month;
    end

    % 5) Format baseline figure
    title('Baseline Monthly Disposable Income over 12 Months (Before Shocks)');
    xlabel('Month');
    ylabel('Disposable Income ($ / £)');
    xlim([0.5, 12.5]);
    xticks(1:12);
    grid on;
    legend('Location', 'eastoutside');
    hold off;
    
    % 6) Plot shock-risk diagnostics
    figure('Name', 'Monte Carlo Shock Risk', 'Position', [150, 150, 1000, 800]);
    
    % Subplot 1: Probability of Debt (%)
    subplot(2, 1, 1);
    bar(prob_debts, 'FaceColor', [0.8500 0.3250 0.0980]);
    title('Probability of Going into Debt (Negative DI) in a Given Month');
    ylabel('Probability (%)');
    xticks(1:num_personas);
    xticklabels(labels);
    xtickangle(25);
    grid on;
    % Add text labels on bars
    for i = 1:num_personas
        text(i, prob_debts(i), sprintf('%.1f%%', prob_debts(i)), ...
            'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom');
    end

    % Subplot 2: Median vs 5th Percentile DI
    subplot(2, 1, 2);
    bar([median_dis, worst_5ths], 'grouped');
    title('Median vs. 5th Percentile Monthly Disposable Income Under Shocks');
    ylabel('Disposable Income ($ / £)');
    xticks(1:num_personas);
    xticklabels(labels);
    xtickangle(25);
    legend('Median DI', '5th Percentile DI (1-in-20 Bad Month)', 'Location', 'best');
    grid on;
    
    % 7) Print summary table
    output_table = cell2table(results, ...
        'VariableNames', {'Persona', 'Avg_Monthly_DI', 'Total_12Mo_DI', ...
                          'Median_DI_after_Shocks', 'Worst_5th_Pctile_DI', 'Prob_of_Debt_Pct'});
    
    disp('-------------------------------------------------------------------------------------------------------------------------');
    disp('                   Monthly Deterministic Rule-Based Accounting Model with Stochastic Shock Analysis                      ');
    disp('-------------------------------------------------------------------------------------------------------------------------');
    disp(output_table);

end

%% ============================================================
%% FILE: run_sensitivity_analysis.m
%% ============================================================

% run_sensitivity_analysis.m
project_root = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(project_root, 'Q1'));

% Load base data
cost_file = fullfile(project_root, 'Q1', 'data', 'essential_costs.csv');
cost_data_orig = readtable(cost_file, 'VariableNamingRule', 'preserve');

personas = struct(...
    'Description', { ...
        'Young Single, TX (US)', ...
        'Young Single, CA (US)', ...
        'Mid-Career Single, NY (US)', ...
        'Mid-Career Family, NY (US)', ...
        'Pre-Retiree, FL (US)', ...
        'Young Single, England (UK)', ...
        'Mid-Career Family, Scotland (UK)', ...
        'Pensioner, Wales (UK)' ...
    }, ...
    'Salary',   {35000, 35000, 120000, 120000, 65000,  35000,   65000,    25000}, ...
    'Age',      {   24,    24,     40,     40,    62,     28,      45,       72}, ...
    'Country',  { 'US',  'US',   'US',   'US',  'US',   'UK',    'UK',     'UK'}, ...
    'Region',   {'Texas', 'California', 'New York', 'New York', 'Florida', 'England', 'Scotland', 'Wales'}, ...
    'Adults',   {    1,     1,      1,      2,     2,      1,       2,        1}, ...
    'Children', {    0,     0,      0,      2,     0,      0,       2,        0} ...
);

factors = {'Salary', 'Base_Housing_Annual', 'Base_Food_Annual', 'Base_Transport_Annual', 'Base_Healthcare_Annual'};
factor_labels = {'Gross Salary', 'Housing Costs', 'Food Costs', 'Transport Costs', 'Healthcare Costs'};
num_factors = numel(factors);
num_personas = numel(personas);

% Arrays to store the boundaries of the swings for the Tornado Chart
% We will analyze Persona 1 (Texas, US) and Persona 6 (England, UK) for the figures
selected_personas = [1, 6]; 
di_minus_10 = zeros(numel(selected_personas), num_factors);
di_plus_10 = zeros(numel(selected_personas), num_factors);
baseline_di = zeros(numel(selected_personas), 1);

% For overall ranking, we compute avg elasticity across ALL personas
elasticity = zeros(num_personas, num_factors);

for p_idx = 1:num_personas
    p = personas(p_idx);
    
    % Baseline calculation
    net_inc = calculate_taxes(p);
    base_ess = calculate_essentials(p, cost_data_orig);
    indiv_ess = apply_oecd_scale(base_ess, p.Adults, p.Children);
    monthly_di = max(net_inc/12 - indiv_ess/12, 0);
    total_baseline_di = sum(monthly_di);
    
    if ismember(p_idx, selected_personas)
        sel_idx = find(selected_personas == p_idx);
        baseline_di(sel_idx) = total_baseline_di;
    end
    
    for f_idx = 1:num_factors
        factor = factors{f_idx};
        
        % -10% change
        cost_data_mod = cost_data_orig;
        p_mod = p;
        if strcmp(factor, 'Salary')
            p_mod.Salary = p.Salary * 0.90;
        else
            cost_data_mod.(factor) = cost_data_mod.(factor) * 0.90;
        end
        net_inc = calculate_taxes(p_mod);
        base_ess = calculate_essentials(p_mod, cost_data_mod);
        indiv_ess = apply_oecd_scale(base_ess, p_mod.Adults, p_mod.Children);
        di_min = sum(max(net_inc/12 - indiv_ess/12, 0));
        
        % +10% change
        cost_data_mod = cost_data_orig;
        p_mod = p;
        if strcmp(factor, 'Salary')
            p_mod.Salary = p.Salary * 1.10;
        else
            cost_data_mod.(factor) = cost_data_mod.(factor) * 1.10;
        end
        net_inc = calculate_taxes(p_mod);
        base_ess = calculate_essentials(p_mod, cost_data_mod);
        indiv_ess = apply_oecd_scale(base_ess, p_mod.Adults, p_mod.Children);
        di_max = sum(max(net_inc/12 - indiv_ess/12, 0));
        
        % Save for tornado
        if ismember(p_idx, selected_personas)
            sel_idx = find(selected_personas == p_idx);
            di_minus_10(sel_idx, f_idx) = di_min;
            di_plus_10(sel_idx, f_idx) = di_max;
        end
        
        % Compute sensitivity/elasticity (absolute \% change in DI for a 10% change in factor)
        % Using the +10% case to calculate impact
        if total_baseline_di > 0
            pct_change_di = abs(di_max - total_baseline_di) / total_baseline_di;
        else
            pct_change_di = 0; % Avoid division by zero if baseline DI is 0
        end
        elasticity(p_idx, f_idx) = pct_change_di;
    end
end

% Rank the factors based on the average elasticity across all personas
avg_elasticity = mean(elasticity, 1) * 100; % as %
[sorted_elast, sort_idx] = sort(avg_elasticity, 'descend');
sorted_labels = factor_labels(sort_idx);

fprintf('\n==== SENSITIVITY RANKING (Most to Least Important) ====\n');
for i = 1:num_factors
    fprintf('%d. %s (Avg impact on Disposable Income: %.1f%%)\n', i, sorted_labels{i}, sorted_elast(i));
end

%% Plot Tornado Charts
figure('Name', 'Sensitivity Analysis Tornado Charts', 'Position', [100, 100, 1200, 500]);

for s = 1:length(selected_personas)
    subplot(1, 2, s);
    p_name = personas(selected_personas(s)).Description;
    base_val = baseline_di(s);
    
    % Sort by swing magnitude for this specific persona to make it a true Tornado
    swings = abs(di_plus_10(s, :) - di_minus_10(s, :));
    [~, p_sort] = sort(swings, 'ascend'); 
    
    % Data for this subplot
    y = 1:num_factors;
    val_min = di_minus_10(s, p_sort);
    val_max = di_plus_10(s, p_sort);
    labels_ord = factor_labels(p_sort);
    
    hold on;
    % For each factor, plot a bar from baseline to min and baseline to max
    for i = 1:num_factors
        % -10% parameter change bar
        b1 = barh(y(i), val_min(i) - base_val, 'FaceColor', [0.8500 0.3250 0.0980], 'EdgeColor', 'none', 'BaseValue', 0);
        % +10% parameter change bar
        b2 = barh(y(i), val_max(i) - base_val, 'FaceColor', [0 0.4470 0.7410], 'EdgeColor', 'none', 'BaseValue', 0);
    end
    
    % Formatting
    plot([0 0], [0 num_factors+1], 'k-', 'LineWidth', 1.5); % Baseline line
    yticks(y);
    yticklabels(labels_ord);
    xlabel('Change in Annual Disposable Income');
    if personas(selected_personas(s)).Country == "US"
        currency = '$';
    else
        currency = '£';
    end
    title(sprintf('Tornado Diagram: %s\nBaseline DI: %s%.0f', p_name, currency, base_val));
    grid on;
    
    if s == 1
        legend([b2, b1], {'+10% Change in Parameter', '-10% Change in Parameter'}, 'Location', 'best');
    end
end


%% ============================================================
%% FILE: Q1_Visualization_Pipeline.m
%% ============================================================

% Q1_Visualization_Pipeline.m
% Generates 4 publication-quality visualizations for 6 specific personas
% based on the methodology in main_Q1_monthly.m

function Q1_Visualization_Pipeline()
    % 1) Resolve project paths and load cost data.
    project_root = fileparts(mfilename('fullpath'));
    q1_dir = project_root;
    cost_file = fullfile(q1_dir, 'data', 'essential_costs.csv');

    if ~isfile(cost_file)
        error('Q1_Visualization_Pipeline:MissingFile', 'Missing required file: %s', cost_file);
    end
    
    addpath(q1_dir);
    
    cost_data = readtable(cost_file, 'VariableNamingRule', 'preserve');

    % 2. Define the 6 Specific Test Personas
    personas = struct(...
        'Description', { ...
            'Baseline US Fam', ...
            'Baseline UK Fam', ...
            'Older Single US', ...
            'Large UK Fam', ...
            'High Income US', ...
            'Low Income US' ...
        }, ...
        'Salary',   {110000, 65000, 75000, 80000, 250000, 40000}, ...
        'Age',      {    35,    35,    62,    38,     30,    50}, ...
        'Country',  {  'US',  'UK',  'US',  'UK',   'US',  'US'}, ...
        'Region',   { 'Texas', 'England', 'Florida', 'Scotland', 'New York', 'California'}, ...
        'Adults',   {     2,     2,     1,     2,      1,     2}, ...
        'Children', {     2,     2,     0,     4,      0,     3} ...
    );

    num_personas = numel(personas);
    low_income_persona_idx = find(strcmp({personas.Description}, 'Low Income US'), 1);
    
    % Storage for results
    metrics = struct('Label', cell(num_personas,1), ...
                     'Gross_Monthly', zeros(num_personas,1), ...
                     'Tax_Monthly', zeros(num_personas,1), ...
                     'Essential_Monthly', zeros(num_personas,1), ...
                     'Base_Disp_Monthly', zeros(num_personas,1), ...
                     'Worst_5th_Month', zeros(num_personas,1), ...
                     'Prob_Debt', zeros(num_personas,1));
    
    % Raw data for Persona 6
    p6_sim_data = [];

    % 3. Run Model for Each Persona
    for i = 1:num_personas
        p = personas(i);
        
        % A. Calculate Taxes (Annual -> Monthly)
        annual_net_income = calculate_taxes(p);
        monthly_net_income = annual_net_income / 12;
        
        annual_gross = p.Salary;
        monthly_gross = annual_gross / 12;
        monthly_tax = monthly_gross - monthly_net_income;
        
        % B. Calculate Essentials (Annual -> Monthly)
        % calculate_essentials returns single adult base annual cost
        annual_base_essentials_scalar = calculate_essentials(p, cost_data); 
        
        % apply_oecd_scale returns individual share of household costs
        annual_indiv_share_essentials = apply_oecd_scale(annual_base_essentials_scalar, p.Adults, p.Children);
        monthly_essentials = annual_indiv_share_essentials / 12;

        % C. Base Monthly Disposable
        % Note: calculate_essentials returns 1x12 array (monthly variation).
        % We need average monthly disposable for the simulation, per main_Q1_monthly.m logic.
        monthly_disposable_array = max(monthly_net_income - monthly_essentials, 0);
        monthly_disposable_scalar = mean(monthly_disposable_array);

        % D. Run Monte Carlo Simulation
        % Run the standard function to get aggregate stats using the MEAN monthly disposable
        stats = simulate_monthly_shocks(monthly_disposable_scalar, p.Age, p.Country, p.Adults, p.Children, 100000);
        
        % Store Metrics
        metrics(i).Label = p.Description;
        metrics(i).Gross_Monthly = monthly_gross;
        metrics(i).Tax_Monthly = monthly_tax;
        metrics(i).Essential_Monthly = mean(monthly_essentials); % Store average for the plot
        metrics(i).Base_Disp_Monthly = monthly_disposable_scalar;
        metrics(i).Worst_5th_Month = stats.Worst_5th_Percentile_Month;
        metrics(i).Prob_Debt = stats.Prob_of_Debt_Percent;
        
        % Special handling for Persona 6 (Low Income US) for Exhibit 2
        % Replicate the shock simulation logic to get the raw data vector
           if ~isempty(low_income_persona_idx) && i == low_income_persona_idx
             p6_sim_data = replicate_shock_simulation_outcome(monthly_disposable_scalar, p.Age, p.Country, p.Adults, p.Children, 100000);
        end
    end
    
    % 4. Generate Figure with 4 Subplots
    fig = figure('Name', 'Q1 Analysis Results', 'Color', 'w', 'Position', [50, 50, 1400, 1000]);
    t = tiledlayout(2, 2, 'Padding', 'compact', 'TileSpacing', 'compact');
    
    % --- Exhibit 1: Proportional Income Burden ---
    nexttile;
    % Data Calculation: [Tax, Essentials, Disposable]
    % We stack these three components.
    % Note: Base_Disp is net - essentials. 
    % Gross = Tax + Net = Tax + (Essentials + Base_Disp) ideally.
    % So stack_data rows should sum roughly to Gross (or very close).
    stack_data = [ [metrics.Tax_Monthly]', [metrics.Essential_Monthly]', [metrics.Base_Disp_Monthly]' ];
    
    % Normalize to percentage of the SUM of these components (which creates a clean 100% bar)
    % This handles cases where Base_Disp was clamped to 0 but debt isn't shown in the stack itself.
    bar_data = stack_data ./ sum(stack_data, 2) * 100;
    
    b = bar(bar_data, 'stacked');
    b(1).FaceColor = [0.6 0.6 0.6]; % Gray for Tax
    b(2).FaceColor = [0.8 0.2 0.2]; % Deep Red for Essentials
    b(3).FaceColor = [0.2 0.6 0.2]; % Green for Disposable
    
    set(gca, 'XTickLabel', {metrics.Label}, 'XTickLabelRotation', 45, 'FontSize', 10);
    ylabel('Percentage of Income (%)', 'FontSize', 11, 'FontWeight', 'bold');
    title('Exhibit 1: Proportional Income Burden', 'FontSize', 12, 'FontWeight', 'bold');
    legend({'Taxes', 'Essentials', 'Disposable Income'}, 'Location', 'eastoutside');
    yline(50, 'k--', 'LineWidth', 1.5, 'Label', '50% Threshold'); 
    ylim([0 100]);
    grid on;

    % --- Exhibit 2: Fat Tail Risk (Persona 6) ---
    nexttile;
    hold on;
    % Kernel Density Estimate
    [f, xi] = ksdensity(p6_sim_data);
    
    % Shade the "Debt Zone" (x < 0)
    debt_indices = xi < 0;
    if any(debt_indices)
        % Fill area under curve for x < 0
        fill([xi(debt_indices) 0], [f(debt_indices) 0], [1 0.8 0.8], 'EdgeColor', 'none', 'DisplayName', 'Debt Zone');
    end
    
    % Plot the density line
    plot(xi, f, 'LineWidth', 2, 'Color', 'k', 'DisplayName', 'Income Distribution');
    
    % Add vertical line at x=0
    xline(0, 'r--', 'LineWidth', 2, 'Label', 'Zero Balance');
    
    xlabel('Monthly Disposable Income ($)', 'FontSize', 11, 'FontWeight', 'bold');
    ylabel('Probability Density', 'FontSize', 11, 'FontWeight', 'bold');
    title({'Exhibit 2: Fat Tail Risk Distribution', '(Persona 6: Low Income US)'}, 'FontSize', 12, 'FontWeight', 'bold');
    legend('Location', 'northeast');
    grid on;
    xlim([min(xi) max(xi)*1.1]);
    box on;
    hold off;

    % --- Exhibit 3: Vulnerability (Grouped Bar) ---
    nexttile;
    % Grouped: [Base Monthly, Worst 5th %]
    vuln_data = [ [metrics.Base_Disp_Monthly]', [metrics.Worst_5th_Month]' ];
    b3 = bar(vuln_data, 'grouped');
    b3(1).FaceColor = [0.2 0.4 0.8]; % Blue
    b3(2).FaceColor = [0.8 0.4 0.2]; % Orange/Red
    
    set(gca, 'XTickLabel', {metrics.Label}, 'XTickLabelRotation', 45, 'FontSize', 10);
    ylabel('Monthly Income ($)', 'FontSize', 11, 'FontWeight', 'bold');
    title('Exhibit 3: Vulnerability by Demographic', 'FontSize', 12, 'FontWeight', 'bold');
    legend({'Base Monthly Income', 'Worst 5th Percentile Month'}, 'Location', 'best');
    yline(0, 'k-', 'LineWidth', 1.5);
    grid on;

    % --- Exhibit 4: Probability of Ruin ---
    nexttile;
    % Line chart
    probs = [metrics.Prob_Debt]';
    x = 1:num_personas;
    
    % Plot line
    plot(x, probs, '-o', 'LineWidth', 2, 'Color', 'b', 'MarkerFaceColor', 'b', 'MarkerSize', 6);
    hold on;
    % Highlight low-income profile.
    if ~isempty(low_income_persona_idx)
        plot(low_income_persona_idx, probs(low_income_persona_idx), 'r*', 'MarkerSize', 15, 'LineWidth', 3);
    end
    
    set(gca, 'XTick', 1:num_personas, 'XTickLabel', {metrics.Label}, 'XTickLabelRotation', 45, 'FontSize', 10);
    ylabel('Probability of Neg. Income (%)', 'FontSize', 11, 'FontWeight', 'bold');
    title('Exhibit 4: Baseline Probability of Ruin', 'FontSize', 12, 'FontWeight', 'bold');
    grid on;
    ylim([0 max(probs)*1.2]); % Give some headroom
    
    % Add data labels for clarity
    text(x, probs, string(round(probs,1))+"%", 'VerticalAlignment', 'bottom', 'HorizontalAlignment', 'center', 'FontSize', 9);

    hold off;
    
end

function simulated_monthly_incomes = replicate_shock_simulation_outcome(monthly_disposable_income, age, country, adults, children, num_sims)
    % Replicates logic of simulate_monthly_shocks to return raw array
    
    % Step A: Severity Parameters (Log-Normal Distribution)
    country = upper(string(country)); % Ensure string comparison works
    if strcmpi(country, 'US')
        mu = 7.6;
        sigma = 0.8;
    elseif strcmpi(country, 'UK')
        mu = 6.48;
        sigma = 0.75;
    else
        error('replicate_shock_simulation_outcome:InvalidCountry', 'Country must be US or UK.');
    end
    
    % Step B: Frequency Parameter (Poisson Distribution)
    base_lambda_monthly = 0.0763;
    
    if age > 40
        age_mod = 1.2;
    else
        age_mod = 1.0;
    end
    
    size_mod = 1.0 + 0.2 * ((adults + children) - 1);
    lambda_monthly = base_lambda_monthly * age_mod * size_mod;
    
    % Step C: Monte Carlo Simulation
    simulated_monthly_incomes = zeros(num_sims, 1);
    
    % Generate number of events
    N = poissrnd(lambda_monthly, num_sims, 1);
    
    for i = 1:num_sims
        if N(i) == 0
            shock_cost = 0;
        else
            % Draw N(i) random samples
            shock_cost = sum(lognrnd(mu, sigma, N(i), 1));
        end
        simulated_monthly_incomes(i) = monthly_disposable_income - shock_cost;
    end
end



