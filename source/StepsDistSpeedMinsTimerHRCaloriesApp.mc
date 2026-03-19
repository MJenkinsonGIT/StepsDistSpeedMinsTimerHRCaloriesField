// Steps Dist Speed Mins + Timer Heart Rate Calories - Combined Data Field

import Toybox.Application;
import Toybox.WatchUi;

class StepsDistSpeedMinsTimerHRCaloriesApp extends Application.AppBase {
    public function initialize() {
        AppBase.initialize();
    }

    public function getInitialView() as [ WatchUi.Views ] or [ WatchUi.Views, WatchUi.InputDelegates ] {
        return [ new StepsDistSpeedMinsTimerHRCaloriesView() ];
    }
}

function getApp() as StepsDistSpeedMinsTimerHRCaloriesApp {
    return Application.getApp() as StepsDistSpeedMinsTimerHRCaloriesApp;
}

