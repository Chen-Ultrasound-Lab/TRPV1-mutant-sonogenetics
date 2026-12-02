function [] = runFiberBehavior_02_260121 (experimentDate, mouseID, stimulationLevel, mouseType)
% runExperiment - Run the complete experiment processing workflow.
%
% Syntax:  runExperiment(experimentDate, mouseID, stimulationLevel, mouseType)
%
% Inputs:
%    experimentDate   - Experiment date as a string (e.g., '20250113')
%    mouseID          - Mouse ID as a string (e.g., 'TX135')
%    stimulationLevel - Stimulation level string (e.g., '102mVpp-1' or '118mVpp-1')
%    mouseType        - Mouse type string (e.g., 'Control', 'Rat-TRPV1', 'FB-TRPV1', or 'Hm-TRPV1')
%
% Example:
%    runExperiment('20250113', 'TX135', '102mVpp-1', 'Rat-TRPV1')
%
% When stimulationLevel contains '102mVpp', pressureValue is set to 1.3.
% When stimulationLevel contains '118mVpp', pressureValue is set to 1.5.
% 20250520

    % Automatically assign pressureValue based on stimulationLevel
    if contains(stimulationLevel, '102mVpp')
         pressureValue = 1.3;
    elseif contains(stimulationLevel, '118mVpp')
         pressureValue = 1.5;
    elseif contains(stimulationLevel, '113mVpp')
         pressureValue = 1.4;
    elseif contains(stimulationLevel, '000mVpp')
         pressureValue = 0;
    else
         error('Unsupported stimulationLevel. Please use a string containing "102mVpp" or "118mVpp".');
    end

    % Automatically determine duty cycle
    if contains(stimulationLevel, '10DC')
        dutycycle = 10;
    elseif contains(stimulationLevel, '20DC')
        dutycycle = 20;
    elseif contains(stimulationLevel, '40DC')
        dutycycle = 40;
    else
        dutycycle = 40; % 
    end
    fprintf('Stimulation Level: %s | Duty Cycle: %d%% | Pressure: %.1f MPa\n', ...
        stimulationLevel, dutycycle, pressureValue);



    % Fixed parameters
    framerate = 30;         % [s], Frame rate of the camera.
    US_time = 15;           % [s], US duration.
    Analysis_US_time = 20;  % [s], Analysis time.
    US_offset = 85;         % [s], Offset time after the end of US treatment.
    triger_thre = 20000;
    pulse_num = 5;
    
    %% Data Path
    % ---- USER SETTING: raw data folder ----
    % Set this to the folder that contains the raw data. Each session is expected in
    % <dataFolderPath>\<experimentDate>\<mouseID>\ and must contain the files
    % <stimulationLevel>_trigger.csv, _calcium.csv, _x.csv, _y.csv and _ori.csv.
    dataFolderPath = 'C:\path\to\raw_data\';   % <-- edit before running
    experimentDate_ID = fullfile(experimentDate, mouseID);
    dataPath = fullfile(dataFolderPath, experimentDate_ID);     % Path where data is located
    
    %% Code Path
    [codePath, ~, ~] = fileparts(mfilename('fullpath'));        % Path where the code is located
    
    %% Results Path
    resultFolderName = [mouseType, '_', mouseID, '_', experimentDate, '_', stimulationLevel];
    % ---- USER SETTING: results folder (write path) ----
    % All outputs are written here. A subfolder is created for each session, and the
    % pooled files behaviorData.mat and calciumData.mat are written directly into this folder.
    resultFolderPath = 'C:\path\to\results\';   % <-- edit before running
    resultPath = fullfile(resultFolderPath, resultFolderName);   % Path where results are located
    if ~exist(resultPath, 'dir')
        mkdir(resultPath);
    end
    
    %% Check if the trigger data file exists (e.g., triggers_TX135_20250113_102mVpp-1.mat)
    triggerFileName = sprintf('triggers_%s_%s_%s.mat', mouseID, experimentDate, stimulationLevel);
    triggerFilePath = fullfile(resultPath, triggerFileName);
    
    if exist(triggerFilePath, 'file')
        disp(['Found trigger file: ', triggerFilePath, '. Proceeding with S1, S2, and S3.']);
    else
        disp(['Trigger file not found: ', triggerFilePath, '. Running S0_USTriggerTest first.']);
        S0_USTriggerTest_01(dataPath, stimulationLevel, triger_thre, mouseID, experimentDate, resultPath, framerate, US_time, US_offset);
    end
    
    % Run the remaining processing scripts
    S1_BehaviorFiber_07(experimentDate, mouseID, stimulationLevel, pressureValue, ...
        mouseType, dataFolderPath, experimentDate_ID, dataPath, codePath, ...
        resultFolderName, resultFolderPath, resultPath, triger_thre, ...
        framerate, US_time, Analysis_US_time, US_offset, pulse_num, dutycycle);

    S2_FiberSelectData_13(experimentDate, mouseID, stimulationLevel, pressureValue, ...
        mouseType, dataFolderPath, experimentDate_ID, dataPath, codePath, ...
        resultFolderName, resultFolderPath, resultPath, triger_thre, ...
        framerate, US_time, pulse_num, dutycycle);

    S3_FiberAnalysisData_12(experimentDate, mouseID, stimulationLevel, pressureValue, mouseType, dataFolderPath, ...
        experimentDate_ID, resultFolderName, resultFolderPath, resultPath, ...
        framerate, US_time, Analysis_US_time, dutycycle);

%     S4_TestMatch_04(experimentDate, mouseID, stimulationLevel, dataFolderPath, experimentDate_ID, resultFolderName, resultFolderPath, resultPath, framerate, pulse_num, dutycycle);


end