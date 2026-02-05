1.server端
    终端1：
    ssh admin1@172.16.13.171 
    (password = 1234)

    conda activate polymetis

    launch_robot.py robot_client=franka_hardware

    终端2：
    ssh admin1@172.16.13.171 
    (password = 1234)

    conda activate polymetis
    cd /Downloads/universal_manipulation_interface/scripts_real

    python ./launch franka_interface_server.py

2.client端
    



