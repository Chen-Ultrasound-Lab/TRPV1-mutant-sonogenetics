clc; clear; close all;

% TRPV1_P1S4_outputData_1117
% Beginner-friendly version for current TRPV1 MT project
%
% Main goal:
% 1) Read splitData_QC.mat
% 2) Select valid trials using current isUsable rule
% 3) Average valid trials within each mouse
% 4) Save old-style outputData only
%
% Current isUsable rule:
%   1 = both behavior and calcium usable
%   2 = behavior-only
%   3 = calcium-only
%   0 = fully excluded
%
% Notes:
% - Behavior uses isUsable == 1 or 2
% - Calcium uses isUsable == 1 or 3
% - Calcium also needs chosen QC field = 1
% - MeanCurve_Calcium below is actually the mean DeltaF/F curve
% - For simplicity, run one pressure condition at a time
% [NEW 1117] Save matching mouseID lists for Zscore and Angular outputs
%            without changing QC, per-mouse averaging, or other calculations
%
% [NEW]
% This version directly uses:
%   qcMode = 'A1' / 'A2' / 'B1' / 'B2'
% 中文：这版不再让你选 Local / Shared / PreMean / PreEvent，
%      而是直接选 A1 / A2 / B1 / B2

%% =========================================================
% 1. Load data
%% =========================================================
load('splitData_QC.mat');   % variable: splitData

if ~exist('splitData','var')
    error('splitData was not found in splitData_QC.mat');
end

%% =========================================================
% 2. User settings
%% =========================================================
% Directly choose one QC mode:
%   A1 = Shared + PreMean
%   A2 = Shared + PreEvent
%   B1 = Local  + PreMean
%   B2 = Local  + PreEvent
% 中文：这里只选 A1 / A2 / B1 / B2
qcMode = 'B1';

pressureCond = '102mVpp';     % change here: '102mVpp' or '118mVpp'

targetDC  = 40;               % target duty cycle
defaultDC = 40;               % if DutyCycle field is missing, use this

fs = 30;
dt = 1 / fs;
dt_min = dt / 60;

% Fixed windows for current TRPV1 MT project
preStartSec = 0;
preEndSec   = 20;
anaStartSec = 20;
anaEndSec   = 40;

idx_pre = preStartSec * fs + 1 : preEndSec * fs;   % 1:600
idx_ana = anaStartSec * fs + 1 : anaEndSec * fs;   % 601:1200
trialTotalPts = 80 * fs;                           % 2400

%% =========================================================
% 3. Get QC field and z-score field from qcMode
%% =========================================================
[qcField, zField, qcLabel] = getFieldsFromMode(qcMode);

fprintf('Pressure     : %s\n', pressureCond);
fprintf('Target DC    : %d\n', targetDC);
fprintf('QC mode      : %s\n', qcMode);
fprintf('QC field     : %s\n', qcField);
fprintf('Z-score field: %s\n', zField);

%% =========================================================
% 4. Initialize outputData
%% =========================================================
outputData = struct();

% Use mouse types that really exist under this pressure / DC
mouseTypeList = {};

for i = 1:numel(splitData)
    x = splitData(i);

    if ~isfield(x,'dataName') || isempty(x.dataName)
        continue;
    end
    if ~contains(x.dataName, pressureCond)
        continue;
    end

    dcValue = getDutyCycleValue(x, defaultDC);
    if dcValue ~= targetDC
        continue;
    end

    if isfield(x,'mouseType') && ~isempty(x.mouseType)
        mouseTypeList{end+1} = x.mouseType; %#ok<AGROW>
    end
end

mouseTypeList = unique(mouseTypeList);

% Pre-create all output fields for each mouseType
for mt = 1:length(mouseTypeList)
    mtName = mouseTypeList{mt};
    mtTag  = matlab.lang.makeValidName(mtName);

    outputData.([mtTag '_Zscore_pre']) = [];
    outputData.([mtTag '_Zscore_post']) = [];
    outputData.([mtTag '_Zscore_mean_delta']) = [];
    outputData.([mtTag '_Zscore_max']) = [];
    outputData.([mtTag '_Zscore_MouseID']) = {}; % [NEW 1117]

    outputData.([mtTag '_Angular_pre']) = [];
    outputData.([mtTag '_Angular_post']) = [];
    outputData.([mtTag '_Angular_mean_delta']) = [];
    outputData.([mtTag '_Angular_max']) = [];
    outputData.([mtTag '_Angular_MouseID']) = {}; % [NEW 1117]

    outputData.([mtTag '_AngularDis_pre']) = [];
    outputData.([mtTag '_AngularDis_post']) = [];
    outputData.([mtTag '_AngularDis_delta']) = [];

    outputData.([mtTag '_Linear_pre']) = [];
    outputData.([mtTag '_Linear_post']) = [];
    outputData.([mtTag '_Linear_mean_delta']) = [];
    outputData.([mtTag '_Linear_max']) = [];

    outputData.([mtTag '_Zscore_AUC_pre']) = [];
    outputData.([mtTag '_Zscore_AUC_post']) = [];
    outputData.([mtTag '_Zscore_AUC_postCorr']) = [];

    outputData.([mtTag '_Angular_AUC_pre']) = [];
    outputData.([mtTag '_Angular_AUC_post']) = [];
    outputData.([mtTag '_Angular_AUC_postCorr']) = [];

    outputData.([mtTag '_MeanCurve_Zscore']) = {};
    outputData.([mtTag '_MeanCurve_Calcium']) = {};
    outputData.([mtTag '_MeanCurve_Angular']) = {};
end

%% =========================================================
% 5. Loop through mice
%% =========================================================
allMouseIDs = unique({splitData.mouseID});

for m = 1:length(allMouseIDs)
    mouseID = allMouseIDs{m};

    % ----------------------------------------
    % Step A. Select all entries of this mouse
    % under chosen pressure/DC and not fully excluded
    % ----------------------------------------
    entriesIdx = [];

    for i = 1:numel(splitData)
        x = splitData(i);

        if ~isfield(x,'mouseID') || isempty(x.mouseID)
            continue;
        end
        if ~strcmp(x.mouseID, mouseID)
            continue;
        end

        if ~isfield(x,'dataName') || isempty(x.dataName)
            continue;
        end
        if ~contains(x.dataName, pressureCond)
            continue;
        end

        dcValue = getDutyCycleValue(x, defaultDC);
        if dcValue ~= targetDC
            continue;
        end

        if ~isfield(x,'isUsable') || isempty(x.isUsable) || ~isnumeric(x.isUsable)
            continue;
        end
        if x.isUsable == 0
            continue;
        end

        entriesIdx(end+1) = i; %#ok<AGROW>
    end

    if isempty(entriesIdx)
        continue;
    end

    % Get mouseType from the first matched row
    mouseType = '';
    for k = 1:length(entriesIdx)
        x0 = splitData(entriesIdx(k));
        if isfield(x0,'mouseType') && ~isempty(x0.mouseType)
            mouseType = x0.mouseType;
            break;
        end
    end

    if isempty(mouseType)
        continue;
    end

    mtTag = matlab.lang.makeValidName(mouseType);

    % ----------------------------------------
    % Temporary storage for one mouse
    % ----------------------------------------
    z_pre = []; z_post = []; z_delta = []; z_max = [];
    a_pre = []; a_post = []; a_delta = []; a_max = [];
    ad_pre = []; ad_post = []; ad_delta = [];
    l_pre = []; l_post = []; l_delta = []; l_max = [];

    z_auc_pre = []; z_auc_post = []; z_auc_postCorr = [];
    a_auc_pre = []; a_auc_post = []; a_auc_postCorr = [];

    zscoreMatrix  = [];
    angularMatrix = [];
    calciumMatrix = [];

    % ----------------------------------------
    % Step B. Loop through valid entries
    % ----------------------------------------
    for k = 1:length(entriesIdx)
        x = splitData(entriesIdx(k));

        %% ---------------- Behavior part ----------------
        % Behavior is valid for isUsable == 1 or 2
        if x.isUsable == 1 || x.isUsable == 2

            % Angular
            if isfield(x,'angularSpeedData') && ~isempty(x.angularSpeedData) && isnumeric(x.angularSpeedData)
                a = x.angularSpeedData(:);

                if length(a) >= idx_ana(end)
                    % Pre / post mean
                    a_pre(end+1)  = mean(a(idx_pre), 'omitnan'); %#ok<AGROW>
                    a_post(end+1) = mean(a(idx_ana), 'omitnan'); %#ok<AGROW>
                    a_delta(end+1)= a_post(end) - a_pre(end); %#ok<AGROW>
                    a_max(end+1)  = max(a(idx_ana)) - mean(a(idx_pre), 'omitnan'); %#ok<AGROW>

                    % Angular displacement
                    ad = cumtrapz(a) * dt_min;
                    ad_pre(end+1)   = ad(idx_pre(end)) - ad(idx_pre(1)); %#ok<AGROW>
                    ad_post(end+1)  = ad(idx_ana(end)) - ad(idx_ana(1)); %#ok<AGROW>
                    ad_delta(end+1) = ad_post(end) - ad_pre(end); %#ok<AGROW>

                    % Angular AUC
                    a_auc_pre(end+1)      = trapz(a(idx_pre)) * dt_min; %#ok<AGROW>
                    a_auc_post(end+1)     = trapz(a(idx_ana)) * dt_min; %#ok<AGROW>
                    a_auc_postCorr(end+1) = trapz(a(idx_ana) - mean(a(idx_pre), 'omitnan')) * dt_min; %#ok<AGROW>

                    angularMatrix = [angularMatrix, a(1:trialTotalPts)]; %#ok<AGROW>
                end
            end

            % Linear
            if isfield(x,'linearSpeedData') && ~isempty(x.linearSpeedData) && isnumeric(x.linearSpeedData)
                l = x.linearSpeedData(:);

                if length(l) >= idx_ana(end)
                    l_pre(end+1)   = mean(l(idx_pre), 'omitnan'); %#ok<AGROW>
                    l_post(end+1)  = mean(l(idx_ana), 'omitnan'); %#ok<AGROW>
                    l_delta(end+1) = l_post(end) - l_pre(end); %#ok<AGROW>
                    l_max(end+1)   = max(l(idx_ana)) - mean(l(idx_pre), 'omitnan'); %#ok<AGROW>
                end
            end
        end

        %% ---------------- Calcium part ----------------
        % Calcium is valid for isUsable == 1 or 3
        % AND chosen QC field must pass
        if x.isUsable == 1 || x.isUsable == 3

            calciumOK = true;

            % chosen QC field
            if ~isfield(x, qcField) || isempty(x.(qcField)) || ~isnumeric(x.(qcField))
                calciumOK = false;
            elseif x.(qcField) ~= 1
                calciumOK = false;
            end

            % chosen z-score field
            if calciumOK
                if ~isfield(x, zField) || isempty(x.(zField)) || ~isnumeric(x.(zField))
                    calciumOK = false;
                else
                    z = x.(zField)(:);
                    if length(z) < idx_ana(end)
                        calciumOK = false;
                    end
                end
            end

            if calciumOK
                z_pre(end+1)   = mean(z(idx_pre), 'omitnan'); %#ok<AGROW>
                z_post(end+1)  = mean(z(idx_ana), 'omitnan'); %#ok<AGROW>
                z_delta(end+1) = z_post(end) - z_pre(end); %#ok<AGROW>
                z_max(end+1)   = max(z(idx_ana)) - mean(z(idx_pre), 'omitnan'); %#ok<AGROW>

                z_auc_pre(end+1)      = trapz(z(idx_pre)) * dt; %#ok<AGROW>
                z_auc_post(end+1)     = trapz(z(idx_ana)) * dt; %#ok<AGROW>
                z_auc_postCorr(end+1) = trapz(z(idx_ana) - mean(z(idx_pre), 'omitnan')) * dt; %#ok<AGROW>

                zscoreMatrix = [zscoreMatrix, z(1:trialTotalPts)]; %#ok<AGROW>

                if isfield(x,'DeltaF_F_Data') && ~isempty(x.DeltaF_F_Data) && isnumeric(x.DeltaF_F_Data)
                    c = x.DeltaF_F_Data(:);
                    if length(c) >= trialTotalPts
                        calciumMatrix = [calciumMatrix, c(1:trialTotalPts)]; %#ok<AGROW>
                    end
                end
            end
        end
    end

    % ----------------------------------------
    % Step C. Skip empty mouse
    % ----------------------------------------
    if isempty(a_pre) && isempty(z_pre)
        continue;
    end

    % ----------------------------------------
    % Step D. Save one mouse into outputData
    % ----------------------------------------
    outputData.([mtTag '_Zscore_pre'])        = [outputData.([mtTag '_Zscore_pre']); safeMean(z_pre)];
    outputData.([mtTag '_Zscore_post'])       = [outputData.([mtTag '_Zscore_post']); safeMean(z_post)];
    outputData.([mtTag '_Zscore_mean_delta']) = [outputData.([mtTag '_Zscore_mean_delta']); safeMean(z_delta)];
    outputData.([mtTag '_Zscore_max'])        = [outputData.([mtTag '_Zscore_max']); safeMean(z_max)];
    outputData.([mtTag '_Zscore_MouseID']){end+1,1} = mouseID; % [NEW 1117] Same row as Zscore pre/post/delta/max/AUC

    outputData.([mtTag '_Angular_pre'])        = [outputData.([mtTag '_Angular_pre']); safeMean(a_pre)];
    outputData.([mtTag '_Angular_post'])       = [outputData.([mtTag '_Angular_post']); safeMean(a_post)];
    outputData.([mtTag '_Angular_mean_delta']) = [outputData.([mtTag '_Angular_mean_delta']); safeMean(a_delta)];
    outputData.([mtTag '_Angular_max'])        = [outputData.([mtTag '_Angular_max']); safeMean(a_max)];
    outputData.([mtTag '_Angular_MouseID']){end+1,1} = mouseID; % [NEW 1117] Same row as Angular pre/post/delta/max/AUC

    outputData.([mtTag '_AngularDis_pre'])   = [outputData.([mtTag '_AngularDis_pre']); safeMean(ad_pre)];
    outputData.([mtTag '_AngularDis_post'])  = [outputData.([mtTag '_AngularDis_post']); safeMean(ad_post)];
    outputData.([mtTag '_AngularDis_delta']) = [outputData.([mtTag '_AngularDis_delta']); safeMean(ad_delta)];

    outputData.([mtTag '_Linear_pre'])        = [outputData.([mtTag '_Linear_pre']); safeMean(l_pre)];
    outputData.([mtTag '_Linear_post'])       = [outputData.([mtTag '_Linear_post']); safeMean(l_post)];
    outputData.([mtTag '_Linear_mean_delta']) = [outputData.([mtTag '_Linear_mean_delta']); safeMean(l_delta)];
    outputData.([mtTag '_Linear_max'])        = [outputData.([mtTag '_Linear_max']); safeMean(l_max)];

    outputData.([mtTag '_Zscore_AUC_pre'])      = [outputData.([mtTag '_Zscore_AUC_pre']); safeMean(z_auc_pre)];
    outputData.([mtTag '_Zscore_AUC_post'])     = [outputData.([mtTag '_Zscore_AUC_post']); safeMean(z_auc_post)];
    outputData.([mtTag '_Zscore_AUC_postCorr']) = [outputData.([mtTag '_Zscore_AUC_postCorr']); safeMean(z_auc_postCorr)];

    outputData.([mtTag '_Angular_AUC_pre'])      = [outputData.([mtTag '_Angular_AUC_pre']); safeMean(a_auc_pre)];
    outputData.([mtTag '_Angular_AUC_post'])     = [outputData.([mtTag '_Angular_AUC_post']); safeMean(a_auc_post)];
    outputData.([mtTag '_Angular_AUC_postCorr']) = [outputData.([mtTag '_Angular_AUC_postCorr']); safeMean(a_auc_postCorr)];

    if ~isempty(zscoreMatrix)
        outputData.([mtTag '_MeanCurve_Zscore']){end+1} = mean(zscoreMatrix, 2, 'omitnan');
    end

    if ~isempty(calciumMatrix)
        outputData.([mtTag '_MeanCurve_Calcium']){end+1} = mean(calciumMatrix, 2, 'omitnan');
    end

    if ~isempty(angularMatrix)
        outputData.([mtTag '_MeanCurve_Angular']){end+1} = mean(angularMatrix, 2, 'omitnan');
    end
end

%% =========================================================
% 6. Save outputData only
%% =========================================================
pressureTag = strrep(pressureCond, 'mVpp', 'mVpp');
% [NEW 1117] Add _MouseID to the .mat filename
outputFile = sprintf('output_Mouse_%s_%dDC_%s_MouseID.mat', ...
    pressureTag, targetDC, qcMode);

save(outputFile, 'outputData');

fprintf('Saved: %s\n', outputFile);
disp('Done. outputData only.');

%% =========================================================
% Local helper functions
%% =========================================================
function [qcField, zField, qcLabel] = getFieldsFromMode(qcMode)
% Map A1/A2/B1/B2 directly to QC field and z-score field
% 中文：直接从 A1 / A2 / B1 / B2 映射到当前使用的字段

switch upper(strtrim(qcMode))
    case 'A1'
        qcField = 'QC_A1_PreMeanPass';
        zField  = 'BaselineZscore';
        qcLabel = 'A1_Shared_PreMean';
    case 'A2'
        qcField = 'QC_A2_PreEventPass';
        zField  = 'BaselineZscore';
        qcLabel = 'A2_Shared_PreEvent';
    case 'B1'
        qcField = 'QC_B1_PreMeanPass';
        zField  = 'BaselineBeforePreZscore';
        qcLabel = 'B1_Local_PreMean';
    case 'B2'
        qcField = 'QC_B2_PreEventPass';
        zField  = 'BaselineBeforePreZscore';
        qcLabel = 'B2_Local_PreEvent';
    otherwise
        error('qcMode must be ''A1'', ''A2'', ''B1'', or ''B2''.');
end
end

function dcValue = getDutyCycleValue(x, defaultDC)

if isfield(x, 'DutyCycle') && ~isempty(x.DutyCycle) && isnumeric(x.DutyCycle)
    dcValue = x.DutyCycle;
elseif isfield(x, 'dutyCycle') && ~isempty(x.dutyCycle) && isnumeric(x.dutyCycle)
    dcValue = x.dutyCycle;
else
    dcValue = defaultDC;
end
end

function y = safeMean(x)

if isempty(x)
    y = NaN;
else
    y = mean(x, 'omitnan');
end
end
