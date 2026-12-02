# MATLAB code for the TRPV1 mutant study

## Overview

MATLAB code used to process the fiber photometry and behavioral data of the TRPV1 mutant study. In each session, mice received five focused ultrasound (US) stimuli while the calcium signal and the behavior of the mouse were recorded.

## Code organization

```
1_Data_Extraction/
    runFiberBehavior_02_260121.m   Processes one session and calls S0 to S3
    S0_USTriggerTest_01.m          Selection of the US onsets
    S1_BehaviorFiber_07.m          Behavioral data (angular and linear speed)
    S2_FiberSelectData_13.m        Fiber photometry signal (dF/F)
    S3_FiberAnalysisData_12.m      Stimulus-aligned calcium data
    BehaviorCalciumClass_1.m       Helper class used by S1
    getPlotColor.m                 Helper function used by S1 and S3
    saveFigureWithTitle.m          Helper function used by S1 and S3

2_Data_Analysis/
    TRPV1_P1S0_MergeMat_0624.m     Merges behavioral and calcium data and marks excluded trials
    TRPV1_P1S1_Zscore_0412.m       Z-score of the calcium signal
    TRPV1_P1S2_Cleanup_0415.m      Quality control of the calcium data
    TRPV1_P1S4_outputData_1117.m   Response measures for each mouse
```

## Requirements

- MATLAB with the Signal Processing Toolbox, the Statistics and Machine Learning Toolbox and the Curve Fitting Toolbox. The minimum MATLAB version has not been determined.
- The data extraction code uses Windows file paths.

## Data processing workflow

```
Raw data -> 1_Data_Extraction -> behaviorData.mat, calciumData.mat -> 2_Data_Analysis -> results
```

`1_Data_Extraction` processes the raw files of each session and adds the stimulus-aligned behavioral and calcium traces to `behaviorData.mat` and `calciumData.mat`. `2_Data_Analysis` uses these two files to exclude trials, apply quality control to the calcium data and calculate the response measures for each mouse. Statistical tests and figures are not included.

## How to run

### Data extraction

1. Set `dataFolderPath` (raw data) and `resultFolderPath` (output) in `runFiberBehavior_02_260121.m`.
2. Add `1_Data_Extraction` to the MATLAB path and run each session:

   ```matlab
   runFiberBehavior_02_260121('YYYYMMDD', '<mouseID>', '102mVpp-1', 'Rat-TRPV1')
   ```

   The mouse type is `Control`, `Rat-TRPV1`, `FB-TRPV1` or `Hm-TRPV1`. The US onsets are selected manually with the mouse in S0.

### Data analysis

Place `behaviorData.mat` and `calciumData.mat` in the current folder, add `2_Data_Analysis` to the MATLAB path and run:

```matlab
TRPV1_P1S0_MergeMat_0624
TRPV1_P1S1_Zscore_0412
TRPV1_P1S2_Cleanup_0415
TRPV1_P1S4_outputData_1117
```

`TRPV1_P1S4_outputData_1117` processes one stimulation level per run (`pressureCond`, `'102mVpp'` or `'118mVpp'`).

## Outputs

- `behaviorData.mat`, `calciumData.mat`: stimulus-aligned data of all sessions (data extraction).
- `splitData.mat`, `splitData_Zscore.mat`, `splitData_QC.mat`: trial-level data (data analysis).
- `output_Mouse_<level>_40DC_B1_MouseID.mat`: response measures for each mouse (data analysis).

## Data availability and limitations

The raw data and intermediate `.mat` files are not included in this repository. The results of the study cannot be reproduced from the code alone.
