% Calculate baseline z-score using two baseline definitions
% Updated: 2026-04
% Alg1: use BaselineData
% Alg2: use BaselineBeforePre

clear; clc;

% Load splitData
load('splitData.mat');   % variable: splitData

for i = 1:length(splitData)
    dF_F = splitData(i).DeltaF_F_Data;            % usually 2400x1
    baseline1 = splitData(i).BaselineData;        % 600x1
    baseline2 = splitData(i).BaselineBeforePre;   % 600x1

    % Initialize outputs
    splitData(i).BaselineZscore = [];
    splitData(i).preUSMeanZ_GlobalBL = NaN;

    splitData(i).BaselineBeforePreZscore = [];
    splitData(i).preUSMeanZ_LocalBL = NaN;

    % Skip if signal is empty
    if isempty(dF_F)
        continue;
    end

    %% -------- Alg1: BaselineData --------
    if ~isempty(baseline1)
        mu1 = mean(baseline1);
        sigma1 = std(baseline1);

        if sigma1 ~= 0
            z1 = (dF_F - mu1) / sigma1;
            splitData(i).BaselineZscore = z1;

            if length(z1) >= 600
                splitData(i).preUSMeanZ_GlobalBL = mean(z1(1:600));
            else
                splitData(i).preUSMeanZ_GlobalBL = mean(z1);
            end
        else
            warning('BaselineData std = 0 at entry %d (%s)', i, splitData(i).dataName);
        end
    end

    %% -------- Alg2: BaselineBeforePre --------
    if ~isempty(baseline2)
        mu2 = mean(baseline2);
        sigma2 = std(baseline2);

        if sigma2 ~= 0
            z2 = (dF_F - mu2) / sigma2;
            splitData(i).BaselineBeforePreZscore = z2;

            if length(z2) >= 600
                splitData(i).preUSMeanZ_LocalBL = mean(z2(1:600));
            else
                splitData(i).preUSMeanZ_LocalBL = mean(z2);
            end
        else
            warning('BaselineBeforePre std = 0 at entry %d (%s)', i, splitData(i).dataName);
        end
    end
end

save('splitData_Zscore.mat', 'splitData');
disp('Saved as splitData_Zscore.mat');