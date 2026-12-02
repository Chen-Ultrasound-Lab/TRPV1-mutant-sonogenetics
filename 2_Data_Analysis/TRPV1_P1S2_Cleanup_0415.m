% Updated: 2026-04
%
% Purpose:
% 1) Load splitData_Zscore.mat
% 2) Calculate four QC flags:
%       QC_A1_PreMeanPass   (Shared + PreMean)
%       QC_A2_PreEventPass  (Shared + PreEvent)
%       QC_B1_PreMeanPass   (Local  + PreMean)
%       QC_B2_PreEventPass  (Local  + PreEvent)
% 3) [NEW Peak] Directly choose ONE QC mode from:
%       'A1' / 'A2' / 'B1' / 'B2'
%    Then calculate:
%       - Calcium/Z-score peaks in 20-40 s
%       - AngularSpeed peaks in 20-40 s
% 4) Save updated structure as splitData_QC.mat
% 5) Plot 4 QC figures
%
% Current isUsable rule:
%   isUsable == 1  -> both usable
%   isUsable == 2  -> behavior-only
%   isUsable == 3  -> calcium-only
%   isUsable == 0  -> fully excluded
%
% Therefore, in this script:
% - Calcium QC uses only isUsable == 1 or 3
% - Angular peak extraction is also gated by the chosen QC field
%
% [NEW Peak] Design in this version:
% - Do NOT use cleanupMethod / cleanupRule / zscoreMethod in user settings
% - Directly use qcMode = 'A1' / 'A2' / 'B1' / 'B2'
% 中文：
% - 这一版最前面只让你选 A1 / A2 / B1 / B2
% - 不再让你看 Local / Shared 这些设置

clear; close all; clc;

%% ---------------- Load ----------------
load('splitData_Zscore.mat');   % variable: splitData

if ~exist('splitData','var')
    error('splitData was not found in splitData_Zscore.mat');
end

%% ---------------- User setting ----------------
% Directly choose one QC mode:
%   'A1' = Shared + PreMean
%   'A2' = Shared + PreEvent
%   'B1' = Local  + PreMean
%   'B2' = Local  + PreEvent
% 中文：这里只选 A1 / A2 / B1 / B2
qcMode = 'B1';

%% ---------------- Parameters ----------------
fs = 30;                 % Hz
preN = fs * 20;          % 600 samples = first 20 s
thrZ_A2 = 3.0;           % z threshold for pre-event QC
minFrames_A2 = 15;       % 15 frames = 0.5 s at 30 Hz
nBins = 100;

fontSize = 20;
fontName = 'Arial';

GFP_green = [144 238 144] / 255;   % light green
dark_red  = [139   0   0] / 255;   % dark red
orange    = [255 165   0] / 255;
blue      = [ 30 144 255] / 255;

%% ---------------- [NEW Peak] Peak settings ----------------
% Peak window = 20-40 s
peakStartSec = 20;
peakEndSec   = 40;
peakStartIdx = peakStartSec * fs + 1;   % 601
peakEndIdx   = peakEndSec * fs;         % 1200

% Calcium/Z-score event rule:
% one valid event = z > 3 for >= 15 frames
caPeakThrZ      = 3.0;
caPeakMinFrames = 15;

% Angular peak rule:
% detect peaks on ABS(angularSpeedData) in 20-40 s
% then save the original signed angular value at each detected peak index
% 中文：先对 abs(angularSpeed) 找峰，再回到原始角速度上取带符号的幅值
angMinPeakProminence = 0;
angMinPeakDistance   = 1;

%% ---------------- [NEW Peak] Map qcMode -> QC field and Z field ----------------
[peakQCField, peakZField, qcModeLabel] = getPeakFieldsFromMode(qcMode);

fprintf('QC mode    : %s\n', qcMode);
fprintf('QC field   : %s\n', peakQCField);
fprintf('Z field    : %s\n', peakZField);
fprintf('QC label   : %s\n', qcModeLabel);

%% ---------------- Initialize all QC fields ----------------
% Use NaN as default:
%   1 = pass
%   0 = fail
%   NaN = not computed / not relevant for calcium QC
for i = 1:length(splitData)
    splitData(i).QC_A1_PreMeanPass  = NaN;
    splitData(i).QC_A2_PreEventPass = NaN;
    splitData(i).QC_B1_PreMeanPass  = NaN;
    splitData(i).QC_B2_PreEventPass = NaN;
end

%% ---------------- [NEW Peak] Initialize peak fields ----------------
% Keep only one common set of peak fields.
% These fields always correspond to the CURRENT selected qcMode.
% 中文：只留一套通用字段，含义由当前 qcMode 决定
for i = 1:length(splitData)
    % Calcium / z-score peaks
    splitData(i).PeakAmp_20to40    = [];
    splitData(i).PeakIdx_20to40    = [];
    splitData(i).PeakMaxAmp_20to40 = NaN;
    splitData(i).PeakMaxIdx_20to40 = NaN;

    % Angular peaks
    splitData(i).AngularPeakAmp_20to40    = [];
    splitData(i).AngularPeakIdx_20to40    = [];
    splitData(i).AngularPeakMaxAmp_20to40 = NaN;
    splitData(i).AngularPeakMaxIdx_20to40 = NaN;
end

%% =========================================================
% Part 1. Build valid mask for Algorithm A (Shared baseline)
%% =========================================================
isValid_A = false(length(splitData),1);

for i = 1:length(splitData)
    usableOK = false;
    if isfield(splitData(i),'isUsable') && ~isempty(splitData(i).isUsable) && isnumeric(splitData(i).isUsable)
        usableOK = ismember(splitData(i).isUsable, [1 3]);
    end

    zOK = isfield(splitData(i),'BaselineZscore') && ~isempty(splitData(i).BaselineZscore);
    preOK = isfield(splitData(i),'preUSMeanZ_GlobalBL') && isfinite(splitData(i).preUSMeanZ_GlobalBL);

    if usableOK && zOK && preOK
        isValid_A(i) = true;
    end
end

validIdx_A = find(isValid_A);
validPre_A = [splitData(isValid_A).preUSMeanZ_GlobalBL]';

if isempty(validPre_A)
    error('No valid entries found for Algorithm A (Shared baseline).');
end

thrP95_A = prctile(validPre_A, 95);
pass_A1 = double(validPre_A < thrP95_A);   % 1 = keep, 0 = remove

%% =========================================================
% Part 2. Build valid mask for Algorithm B (Local baseline)
%% =========================================================
isValid_B = false(length(splitData),1);

for i = 1:length(splitData)
    usableOK = false;
    if isfield(splitData(i),'isUsable') && ~isempty(splitData(i).isUsable) && isnumeric(splitData(i).isUsable)
        usableOK = ismember(splitData(i).isUsable, [1 3]);
    end

    zOK = isfield(splitData(i),'BaselineBeforePreZscore') && ~isempty(splitData(i).BaselineBeforePreZscore);
    preOK = isfield(splitData(i),'preUSMeanZ_LocalBL') && isfinite(splitData(i).preUSMeanZ_LocalBL);

    if usableOK && zOK && preOK
        isValid_B(i) = true;
    end
end

validIdx_B = find(isValid_B);
validPre_B = [splitData(isValid_B).preUSMeanZ_LocalBL]';

if isempty(validPre_B)
    error('No valid entries found for Algorithm B (Local baseline).');
end

thrP95_B = prctile(validPre_B, 95);
pass_B1 = double(validPre_B < thrP95_B);   % 1 = keep, 0 = remove

%% =========================================================
% Part 3. Write back A1 and A2
%% =========================================================
for k = 1:length(validIdx_A)
    idx = validIdx_A(k);

    % A1 = P95 threshold QC
    splitData(idx).QC_A1_PreMeanPass = pass_A1(k);

    % A2 = Pre-event QC in first 20 s
    z = splitData(idx).BaselineZscore(:);
    z_pre = z(1:min(preN, numel(z)));

    above = (z_pre > thrZ_A2);
    d = diff([false; above; false]);
    runStarts = find(d == 1);
    runEnds   = find(d == -1) - 1;
    runLens   = runEnds - runStarts + 1;

    preEvent = any(runLens >= minFrames_A2);

    if preEvent
        splitData(idx).QC_A2_PreEventPass = 0;
    else
        splitData(idx).QC_A2_PreEventPass = 1;
    end
end

%% =========================================================
% Part 4. Write back B1 and B2
%% =========================================================
for k = 1:length(validIdx_B)
    idx = validIdx_B(k);

    % B1 = P95 threshold QC
    splitData(idx).QC_B1_PreMeanPass = pass_B1(k);

    % B2 = Pre-event QC in first 20 s
    z = splitData(idx).BaselineBeforePreZscore(:);
    z_pre = z(1:min(preN, numel(z)));

    above = (z_pre > thrZ_A2);
    d = diff([false; above; false]);
    runStarts = find(d == 1);
    runEnds   = find(d == -1) - 1;
    runLens   = runEnds - runStarts + 1;

    preEvent = any(runLens >= minFrames_A2);

    if preEvent
        splitData(idx).QC_B2_PreEventPass = 0;
    else
        splitData(idx).QC_B2_PreEventPass = 1;
    end
end

%% =========================================================
% Part 5. [NEW Peak] Extract Calcium/Zscore peaks + Angular peaks
%% =========================================================
% Rule:
% 1) Trial must pass the CURRENT chosen QC field
% 2) Calcium peaks use CURRENT chosen z-score field
% 3) Angular peaks use angularSpeedData
% 4) No QC pass -> no peak values
%
% 中文：
% - 现在完全跟 A1 / A2 / B1 / B2 走
% - 不再出现 Local / Shared 这些用户设置
for i = 1:length(splitData)

    %% ---------------- Calcium / Z-score peaks ----------------
    [peakAmp, peakIdx, peakMaxAmp, peakMaxIdx] = getCalciumPeakInfoOneEntry( ...
        splitData(i), peakZField, peakQCField, ...
        peakStartIdx, peakEndIdx, caPeakThrZ, caPeakMinFrames);

    splitData(i).PeakAmp_20to40    = peakAmp;
    splitData(i).PeakIdx_20to40    = peakIdx;
    splitData(i).PeakMaxAmp_20to40 = peakMaxAmp;
    splitData(i).PeakMaxIdx_20to40 = peakMaxIdx;

    %% ---------------- Angular peaks ----------------
    [angPeakAmp, angPeakIdx, angPeakMaxAmp, angPeakMaxIdx] = getAngularPeakInfoOneEntry( ...
        splitData(i), peakQCField, ...
        peakStartIdx, peakEndIdx, angMinPeakProminence, angMinPeakDistance);

    splitData(i).AngularPeakAmp_20to40    = angPeakAmp;
    splitData(i).AngularPeakIdx_20to40    = angPeakIdx;
    splitData(i).AngularPeakMaxAmp_20to40 = angPeakMaxAmp;
    splitData(i).AngularPeakMaxIdx_20to40 = angPeakMaxIdx;
end

%% ---------------- Save ----------------
save('splitData_QC.mat', 'splitData');
disp('Saved as splitData_QC.mat');

%% ---------------- Collect flags for plotting ----------------
A2flag = [splitData(validIdx_A).QC_A2_PreEventPass]';
B2flag = [splitData(validIdx_B).QC_B2_PreEventPass]';

%% =========================================================
% Figure 1: A1 = Shared baseline P95 threshold QC
%% =========================================================
figure('Color', 'w');

edgesA1 = linspace(min(validPre_A), max(validPre_A), nBins+1);

h1 = histogram(validPre_A(validPre_A < thrP95_A), edgesA1, ...
    'FaceColor', GFP_green, 'EdgeColor', 'none');
hold on;

h2 = histogram(validPre_A(validPre_A >= thrP95_A), edgesA1, ...
    'FaceColor', dark_red, 'EdgeColor', 'none');

yl = ylim;
plot([thrP95_A thrP95_A], yl, 'k--', 'LineWidth', 1.2);
text(thrP95_A, yl(2)*0.95, sprintf('  P95 = %.2f', thrP95_A), ...
    'FontSize', fontSize, 'FontName', fontName, 'Color', 'k', ...
    'HorizontalAlignment', 'left');

xlabel('Pre-Stimulation Calcium Mean (Z-score)', 'FontSize', fontSize, 'FontName', fontName);
ylabel('Count', 'FontSize', fontSize, 'FontName', fontName);
title('A1: Shared baseline mean threshold QC (95th percentile)', ...
    'FontSize', fontSize, 'FontName', fontName);
set(gca, 'FontSize', fontSize, 'FontName', fontName);
grid on;
legend([h1 h2], {'Included (keep)', 'Excluded (remove)'}, 'Location', 'northeast');
hold off;

saveas(gcf, 'A1_preUSMeanZ_GlobalBL_hist_P95colored.tif');
saveas(gcf, 'A1_preUSMeanZ_GlobalBL_hist_P95colored.fig');

%% =========================================================
% Figure 2: A2 = Shared baseline pre-event QC
%% =========================================================
figure('Color','w');

edgesA2 = linspace(min(validPre_A), max(validPre_A), nBins+1);

hPass = histogram(validPre_A(A2flag==1), edgesA2, ...
    'FaceColor', blue, 'EdgeColor', 'none');
hold on;

hFail = histogram(validPre_A(A2flag==0), edgesA2, ...
    'FaceColor', orange, 'EdgeColor', 'none');

xlabel('Pre-Stimulation Calcium Mean (Z-score)', 'FontSize', fontSize, 'FontName', fontName);
ylabel('Count', 'FontSize', fontSize, 'FontName', fontName);
title(sprintf('A2: Shared baseline pre-event QC (thrZ=%.1f, minFrames=%d)', ...
    thrZ_A2, minFrames_A2), ...
    'FontSize', fontSize, 'FontName', fontName);
set(gca, 'FontSize', fontSize, 'FontName', fontName);
grid on;
legend([hPass hFail], {'Included (keep)', 'Excluded (remove)'}, 'Location', 'northeast');
hold off;

saveas(gcf, 'A2_hist_by_QCflag.tif');
saveas(gcf, 'A2_hist_by_QCflag.fig');

%% =========================================================
% Figure 3: B1 = Local baseline P95 threshold QC
%% =========================================================
figure('Color', 'w');

edgesB1 = linspace(min(validPre_B), max(validPre_B), nBins+1);

h1 = histogram(validPre_B(validPre_B < thrP95_B), edgesB1, ...
    'FaceColor', GFP_green, 'EdgeColor', 'none');
hold on;

h2 = histogram(validPre_B(validPre_B >= thrP95_B), edgesB1, ...
    'FaceColor', dark_red, 'EdgeColor', 'none');

yl = ylim;
plot([thrP95_B thrP95_B], yl, 'k--', 'LineWidth', 1.2);
text(thrP95_B, yl(2)*0.95, sprintf('  P95 = %.2f', thrP95_B), ...
    'FontSize', fontSize, 'FontName', fontName, 'Color', 'k', ...
    'HorizontalAlignment', 'left');

xlabel('Pre-Stimulation Calcium Mean (Z-score)', 'FontSize', fontSize, 'FontName', fontName);
ylabel('Count', 'FontSize', fontSize, 'FontName', fontName);
title('B1: Local baseline mean threshold QC (95th percentile)', ...
    'FontSize', fontSize, 'FontName', fontName);
set(gca, 'FontSize', fontSize, 'FontName', fontName);
grid on;
legend([h1 h2], {'Included (keep)', 'Excluded (remove)'}, 'Location', 'northeast');
hold off;

saveas(gcf, 'B1_preUSMeanZ_LocalBL_hist_P95colored.tif');
saveas(gcf, 'B1_preUSMeanZ_LocalBL_hist_P95colored.fig');

%% =========================================================
% Figure 4: B2 = Local baseline pre-event QC
%% =========================================================
figure('Color','w');

edgesB2 = linspace(min(validPre_B), max(validPre_B), nBins+1);

hPass = histogram(validPre_B(B2flag==1), edgesB2, ...
    'FaceColor', blue, 'EdgeColor', 'none');
hold on;

hFail = histogram(validPre_B(B2flag==0), edgesB2, ...
    'FaceColor', orange, 'EdgeColor', 'none');

xlabel('Pre-Stimulation Calcium Mean (Z-score)', 'FontSize', fontSize, 'FontName', fontName);
ylabel('Count', 'FontSize', fontSize, 'FontName', fontName);
title(sprintf('B2: Local baseline pre-event QC (thrZ=%.1f, minFrames=%d)', ...
    thrZ_A2, minFrames_A2), ...
    'FontSize', fontSize, 'FontName', fontName);
set(gca, 'FontSize', fontSize, 'FontName', fontName);
grid on;
legend([hPass hFail], {'Included (keep)', 'Excluded (remove)'}, 'Location', 'northeast');
hold off;

saveas(gcf, 'B2_hist_by_QCflag.tif');
saveas(gcf, 'B2_hist_by_QCflag.fig');

%% =========================================================
% Local helper functions
%% =========================================================
function [peakQCField, peakZField, qcModeLabel] = getPeakFieldsFromMode(qcMode)
% Map A1/A2/B1/B2 directly to the QC field and z-score field

switch upper(strtrim(qcMode))
    case 'A1'
        peakQCField = 'QC_A1_PreMeanPass';
        peakZField  = 'BaselineZscore';
        qcModeLabel = 'A1_Shared_PreMean';
    case 'A2'
        peakQCField = 'QC_A2_PreEventPass';
        peakZField  = 'BaselineZscore';
        qcModeLabel = 'A2_Shared_PreEvent';
    case 'B1'
        peakQCField = 'QC_B1_PreMeanPass';
        peakZField  = 'BaselineBeforePreZscore';
        qcModeLabel = 'B1_Local_PreMean';
    case 'B2'
        peakQCField = 'QC_B2_PreEventPass';
        peakZField  = 'BaselineBeforePreZscore';
        qcModeLabel = 'B2_Local_PreEvent';
    otherwise
        error('qcMode must be ''A1'', ''A2'', ''B1'', or ''B2''.');
end
end

function [peakAmp, peakIdx, peakMaxAmp, peakMaxIdx] = getCalciumPeakInfoOneEntry( ...
    oneEntry, zFieldName, qcFieldName, startIdx, endIdx, peakThrZ, peakMinFrames)
% Get 20-40 s calcium/z-score peaks for one entry

peakAmp    = [];
peakIdx    = [];
peakMaxAmp = NaN;
peakMaxIdx = NaN;

if ~(isfield(oneEntry, qcFieldName) && ~isempty(oneEntry.(qcFieldName)) && ...
        isnumeric(oneEntry.(qcFieldName)) && oneEntry.(qcFieldName) == 1)
    return;
end

if ~(isfield(oneEntry, zFieldName) && ~isempty(oneEntry.(zFieldName)) && ...
        isnumeric(oneEntry.(zFieldName)))
    return;
end

z = oneEntry.(zFieldName)(:);

if numel(z) < endIdx
    return;
end

zWin = z(startIdx:endIdx);

[peakAmp, peakIdx, peakMaxAmp, peakMaxIdx] = extractEventPeaksFromWindow( ...
    zWin, startIdx, peakThrZ, peakMinFrames);
end

function [peakAmp, peakIdx, peakMaxAmp, peakMaxIdx] = getAngularPeakInfoOneEntry( ...
    oneEntry, qcFieldName, startIdx, endIdx, minProm, minDist)
% Get 20-40 s angularSpeed peaks for one entry
% Detect peaks on abs(angularSpeed), but store original signed amplitude

peakAmp    = [];
peakIdx    = [];
peakMaxAmp = NaN;
peakMaxIdx = NaN;

if ~(isfield(oneEntry, qcFieldName) && ~isempty(oneEntry.(qcFieldName)) && ...
        isnumeric(oneEntry.(qcFieldName)) && oneEntry.(qcFieldName) == 1)
    return;
end

if ~(isfield(oneEntry, 'angularSpeedData') && ~isempty(oneEntry.angularSpeedData) && ...
        isnumeric(oneEntry.angularSpeedData))
    return;
end

a = oneEntry.angularSpeedData(:);

if numel(a) < endIdx
    return;
end

aWin = a(startIdx:endIdx);

if minProm > 0
    [~, locs] = findpeaks(abs(aWin), 'MinPeakProminence', minProm, 'MinPeakDistance', minDist);
else
    [~, locs] = findpeaks(abs(aWin), 'MinPeakDistance', minDist);
end

if isempty(locs)
    return;
end

peakIdx = locs(:) + startIdx - 1;
peakAmp = a(peakIdx);   % signed angular value at those peak locations

[~, pos] = max(abs(peakAmp));
peakMaxAmp = peakAmp(pos);
peakMaxIdx = peakIdx(pos);
end

function [peakAmp, peakIdx, peakMaxAmp, peakMaxIdx] = extractEventPeaksFromWindow( ...
    xWin, startIdx, peakThrZ, peakMinFrames)
% One calcium event = continuous z > threshold for >= min frames
% One peak = maximum point inside that event

peakAmp    = [];
peakIdx    = [];
peakMaxAmp = NaN;
peakMaxIdx = NaN;

if isempty(xWin)
    return;
end

xWin = xWin(:);

above = (xWin > peakThrZ);
d = diff([false; above; false]);

runStarts = find(d == 1);
runEnds   = find(d == -1) - 1;

if isempty(runStarts)
    return;
end

runLens = runEnds - runStarts + 1;

for r = 1:length(runStarts)
    if runLens(r) >= peakMinFrames
        seg = xWin(runStarts(r):runEnds(r));
        [segMax, segMaxRelIdx] = max(seg);

        absIdx = startIdx + runStarts(r) + segMaxRelIdx - 2;

        peakAmp(end+1,1) = segMax; %#ok<AGROW>
        peakIdx(end+1,1) = absIdx; %#ok<AGROW>
    end
end

if ~isempty(peakAmp)
    [peakMaxAmp, pos] = max(peakAmp);
    peakMaxIdx = peakIdx(pos);
end
end
