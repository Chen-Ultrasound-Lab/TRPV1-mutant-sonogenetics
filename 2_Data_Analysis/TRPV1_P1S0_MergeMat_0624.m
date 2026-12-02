%% Merge & Split behavior/calcium data by dataName
% Date: 2025-09-19
% This script:
% 1) Merge behaviorData.mat and calciumData.mat by dataName (1-to-1)
% 2) Trim CalciumData from 2401x5 to 2400x5 (drop last row)
% 3) Split each 2400x5 into five 2400x1 trials (add stimNumber, stimName)
%    BaselineData (600x1) is copied the same to all five trials
%    BaselineBeforePre (600x5) is split into five 600x1 trials
% 4) Add isUsable (default 1) and exclusionReason (default '' / empty)
%
% How to mark unusable data:
% - Edit "exclusionList" at the bottom. Example is given.
clear; clc;

%% --------------- Load two .mat files ---------------
% Each file should contain ONE struct array. Typical variable names:
%   behaviorData  (has: dataName, angularSpeedData, linearSpeedData, ...)
%   calciumData   (has: dataName, ZscoreData, CalciumData, BaselineData)

b = load('behaviorData.mat');
c = load('calciumData.mat');

% Get the first variable from each file (beginner approach)
bVarNames = fieldnames(b);
cVarNames = fieldnames(c);
behaviorData = b.(bVarNames{1});
calciumData  = c.(cVarNames{1});

fprintf('Loaded %d behavior rows, %d calcium rows.\n', numel(behaviorData), numel(calciumData));
%% --------------- Step 1: Merge by dataName ---------------
% We do a simple double-loop search.
merged = struct([]);   % will grow
m = 0;

for i = 1:numel(behaviorData)
    dn = behaviorData(i).dataName;  % dataName (string/char)

    % find a match in calciumData with the same dataName
    matchIndex = 0;
    for j = 1:numel(calciumData)
        if strcmp( dn, calciumData(j).dataName )
            matchIndex = j;
            break;
        end
    end

    if matchIndex == 0
        % No match found
        warning('No calcium match for dataName: %s. Skipped.', dn);
        continue;
    end

    % --- read behavior matrices (expected 2400x5) ---
    ang = behaviorData(i).angularSpeedData;
    lin = behaviorData(i).linearSpeedData;
    
    % --- read calcium matrices ---
    % Z   = calciumData(matchIndex).ZscoreData;      % 2400x5
    C   = calciumData(matchIndex).DeltaF_F_Data;     % 2401x5 OR 2400x5
    B   = calciumData(matchIndex).BaselineData;    % 600x1
    P   = calciumData(matchIndex).BaselineBeforePre;   % 600x5

    % --- add mouseID ---
    tokens = regexp(dn, '_(TX\d+)_', 'tokens');
    if ~isempty(tokens)
        mouseID = tokens{1}{1};   % like 'TX206'
    else
        mouseID = '';
    end

    % --- Step 2: trim CalciumData to 2400x5 if it is 2401x5 ---
    if size(C,1) == 2401
        C = C(1:2400, :); % drop the last row of each column
    end

    % Create one merged row
    m = m + 1;
    merged(m).dataName         = dn;
    merged(m).mouseType        = behaviorData(i).mouseType;   % 
    merged(m).mouseID          = mouseID;
    merged(m).angularSpeedData = ang;   % 2400x5
    merged(m).linearSpeedData  = lin;   % 2400x5
    % merged(m).ZscoreData       = Z;     % 2400x5
    merged(m).DeltaF_F_Data      = C;     % 2400x5
    merged(m).BaselineData     = B;     % 600x1
    merged(m).BaselineBeforePre = P;   % 600x5
    merged(m).isUsable         = 1;     % default usable
    merged(m).exclusionReason  = '';    % default empty string
end

save('mergedData.mat', 'merged');
fprintf('Merged %d rows -> saved to mergedData.mat\n', numel(merged));

%% --------------- Step 3: Split into 5 trials ---------------
% For each merged row, make 5 rows (stim 1..5), each 2400x1.
splitData = struct([]);
k = 0;

for i = 1:numel(merged)
    for s = 1:5
        k = k + 1;
        splitData(k).dataName         = merged(i).dataName;
        splitData(k).mouseType        = merged(i).mouseType;      %
        splitData(k).mouseID          = merged(i).mouseID;
        splitData(k).stimNumber       = s;                      % 1..5
        splitData(k).stimName         = sprintf('Stim%d', s);   % "Stim1".."Stim5"

        % take one column (2400x1) from each matrix
        splitData(k).angularSpeedData = merged(i).angularSpeedData(:, s);
        splitData(k).linearSpeedData  = merged(i).linearSpeedData(:, s);
        % splitData(k).ZscoreData       = merged(i).ZscoreData(:, s);
        splitData(k).DeltaF_F_Data      = merged(i).DeltaF_F_Data(:, s);
        splitData(k).BaselineBeforePre  = merged(i).BaselineBeforePre(:, s);   % 600x1 for this stim

        % same BaselineData for all five trials under the same condition
        splitData(k).BaselineData     = merged(i).BaselineData; % 600x1 copy

        % usability fields (default)
        splitData(k).isUsable         = 1;
        splitData(k).exclusionReason  = '';
    end
end

save('splitData.mat', 'splitData');
fprintf('Split to %d rows -> saved to splitData.mat\n', numel(splitData));

%% --------------- Step 4: Mark unusable data ---------------
% HOW TO USE:
%   - Put your rules into "exclusionList" below.
%   - Each rule is one row: { dataName, stimNumber, reason }
%   - stimNumber:
%       * 1..5  -> mark ONLY that stimulus for that dataName
%       * 0     -> mark ALL five stimuli for that dataName
%
% EXAMPLE:
%   If you mean "TX207_20250905_120mVpp-2 has Transducer out"
%   and you want to mark ALL 5 stims for that recording:
%       {'TX207_20250905_120mVpp-2', 0, 'Transducer out'}
%   If you want ONLY Stim 3 to be unusable:
%       {'TX207_20250905_120mVpp-2', 3, 'Transducer out'}

exclusionList = {
    % {'your_dataName_here', stimNumber, 'Reason text'}
    % === Your example (ALL stims) ===
    % 'TX207_20250905_120mVpp-2', 0, 'Transducer out';
    'Hm-TRPV1_TX264_20260219_102mVpp-1', 0, 'Baseplate broken';
    'Hm-TRPV1_TX264_20260220_118mVpp-1', 0, 'Baseplate broken';
    'FB-TRPV1_TX253_20260217_102mVpp-1', 0, 'Bubbles';
    'Control_TX231_20260203_102mVpp-1', 0, '22C environment';
    'Control_TX232_20260203_102mVpp-1', 0, '22C environment';
    'Control_TX233_20260203_102mVpp-1', 0, '22C environment';
    'Rat-TRPV1_TX242_20260204_102mVpp-1', 0, '22C environment';
    'Rat-TRPV1_TX244_20260204_118mVpp-1', 0, '22C environment';
    'Rat-TRPV1_TX245_20260204_102mVpp-1', 0, '22C environment';
    'Rat-TRPV1_TX245_20260204_102mVpp-2', 0, '22C environment';
    'Rat-TRPV1_TX241_20260205_102mVpp-1', 0, '22C environment';
    'Rat-TRPV1_TX241_20260205_118mVpp-1', 0, '22C environment';
    'Rat-TRPV1_TX242_20260205_102mVpp-1', 0, '22C environment';
    'Rat-TRPV1_TX243_20260205_102mVpp-1', 0, '22C environment';
    'Rat-TRPV1_TX243_20260205_118mVpp-1', 0, '22C environment';
    'Rat-TRPV1_TX245_20260718_118mVpp-1', 0, 'Baseplace broken and blue light leak';
    'Rat-TRPV1_TX245_20260425_118mVpp-1', 0, 'Baseplace broken and blue light leak';
    'Rat-TRPV1_TX247_20260211_118mVpp-1', 4, 'Transducer out';
    'Rat-TRPV1_TX247_20260211_118mVpp-1', 5, 'Transducer out';
    % 'Rat-TRPV1_TX245_20260725_118mVpp-1', 0, 'Calcium error';
    % === Another example (ONLY Stim 3) ===
    % {'TX207_20250905_120mVpp-2', 3, 'Transducer out'}
};
% Apply the rules
for r = 1:size(exclusionList, 1)
    dn  = exclusionList{r, 1};
    sn  = exclusionList{r, 2};
    why = exclusionList{r, 3};

    for i = 1:numel(splitData)
        if strcmp(splitData(i).dataName, dn)
            if sn == 0 || splitData(i).stimNumber == sn
                splitData(i).isUsable        = 0;
                splitData(i).exclusionReason = why;
                fprintf('Marked unusable: %s | Stim %d | %s\n', dn, splitData(i).stimNumber, why);
            end
        end
    end
end
%% Only behavior
% %{
excludeAllList = {
    'Control_TX234_20260202_102mVpp-1', 'Calcium setting error';
    'Control_TX235_20260202_102mVpp-1', 'Calcium setting error';
    'Control_TX239_20260408_102mVpp-1', 'Calcium setting error';
    'Control_TX239_20260410_118mVpp-1', 'Calcium setting error';
    'FB-TRPV1_TX258_20260326_118mVpp-1', 'Calcium problem';    
};

for r = 1:size(excludeAllList,1)
    targetName = excludeAllList{r,1};
    reasonText = excludeAllList{r,2};

    for i = 1:numel(splitData)
        if strcmp(splitData(i).dataName, targetName)
            splitData(i).isUsable        = 2;
            splitData(i).exclusionReason = reasonText;
        end
    end

    fprintf('All stims under %s marked unusable: %s\n', ...
        targetName, reasonText);
end
%}
%% Only calcium
excludeBehaviorOnlyList = {
    % 'SomeMouse_20260408_102mVpp-1', 'Behavior tracking error';
    % 'SomeMouse_20260410_118mVpp-1', 'The cable was tangled';
    'Rat-TRPV1_TX241_20260210_102mVpp-1', 'The cable was tangled';
    'Rat-TRPV1_TX241_20260210_118mVpp-1', 'The cable was tangled';
    'Rat-TRPV1_TX242_20260210_102mVpp-1', 'The cable was tangled';
    'Rat-TRPV1_TX242_20260210_118mVpp-1', 'The cable was tangled';
    'Rat-TRPV1_TX243_20260210_102mVpp-1', 'The cable was tangled';
    'Rat-TRPV1_TX243_20260210_118mVpp-1', 'The cable was tangled';
    'FB-TRPV1_TX251_20260218_118mVpp-1', 'Eating';
};

for r = 1:size(excludeBehaviorOnlyList,1)
    targetName = excludeBehaviorOnlyList{r,1};
    reasonText = excludeBehaviorOnlyList{r,2};

    for i = 1:numel(splitData)
        if strcmp(splitData(i).dataName, targetName)
            splitData(i).isUsable = 3;   % example: only calcium
            splitData(i).exclusionReason = reasonText;
        end
    end

    fprintf('All stims under %s marked as calcium-only: %s\n', ...
        targetName, reasonText);
end


% add note
notionList = {
    % {'your_dataName_here', stimNumber, 'Reason text'}
    % === Your example (ALL stims) ===
    % 'TX207_20250905_120mVpp-2', 0, 'Transducer out';


    % === Another example (ONLY Stim 3) ===
    % {'TX207_20250905_120mVpp-2', 3, 'Transducer out'}
};
% Apply the rules
for r = 1:size(notionList, 1)
    dn  = notionList{r, 1};
    sn  = notionList{r, 2};
    why = notionList{r, 3};

    for i = 1:numel(splitData)
        if strcmp(splitData(i).dataName, dn)
            if sn == 0 || splitData(i).stimNumber == sn
                splitData(i).isUsable = 1;
                splitData(i).exclusionReason = why;
                fprintf('Marked notes: %s | Stim %d | %s\n', dn, splitData(i).stimNumber, why);
            end
        end
    end
end

save('splitData.mat', 'splitData');

%{
isUsable == 1 → both usable
isUsable == 2 → behavior-only
isUsable == 3 → calcium-only
isUsable == 0 → fully excluded
%}