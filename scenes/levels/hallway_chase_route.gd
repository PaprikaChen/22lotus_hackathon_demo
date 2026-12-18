extends RefCounted
## 游廊追逐关的地面上沿（世界坐标，x 递增）。
## 普通地面按不透明像素上沿生成。石像堆和太湖石区使用按美术标注描出的通行线。

## 常驻的地面（主体-地面 1/2/4、佛像坑、近景-假山路），每段一个上沿折线。
const GROUND_0: PackedVector2Array = [
	Vector2(0, 515), Vector2(393.5, 515), Vector2(416.5, 510), Vector2(425.5, 503), Vector2(451.5, 498), Vector2(465.5, 491), Vector2(471.5, 491), Vector2(491.5, 485), Vector2(511.5, 475), Vector2(514.5, 475), Vector2(522.5, 470), Vector2(553.5, 460), Vector2(567.5, 453), Vector2(580.5, 450), Vector2(590.5, 445), Vector2(602.5, 443), Vector2(609.5, 440), Vector2(615.5, 440), Vector2(620.5, 444), Vector2(626, 445)]
const GROUND_1: PackedVector2Array = [
	Vector2(641, 539), Vector2(657.5, 532), Vector2(674.5, 521), Vector2(678.5, 497),
	Vector2(682.5, 491), Vector2(683.5, 473), Vector2(697.5, 443), Vector2(701.5, 442),
	Vector2(709.5, 448), Vector2(712.5, 448), Vector2(765.5, 475), Vector2(780.5, 480),
	Vector2(791.5, 487), Vector2(812.5, 497), Vector2(815.5, 500), Vector2(827.5, 505),
	Vector2(834.5, 507), Vector2(844.5, 505), Vector2(878.5, 505), Vector2(884.5, 509),
	Vector2(905.5, 515), Vector2(918.5, 523), Vector2(928.5, 527), Vector2(934.5, 532),
	Vector2(943.5, 535),
	## 石像堆后的连续通道，按标注红线走三处圆缓起伏。
	Vector2(1352.5, 535), Vector2(1369.7, 535), Vector2(1386.9, 535), Vector2(1404.1, 535),
	Vector2(1421.2, 535), Vector2(1438.4, 535), Vector2(1455.6, 535), Vector2(1472.8, 535),
	Vector2(1490, 535), Vector2(1506, 535.1), Vector2(1522, 535.4), Vector2(1538, 535.6),
	Vector2(1554, 535.9), Vector2(1570, 536), Vector2(1586.7, 535.5), Vector2(1603.3, 534.3),
	Vector2(1620, 533), Vector2(1633.8, 531.9), Vector2(1647.5, 530.6), Vector2(1661.2, 529),
	Vector2(1675, 527), Vector2(1690, 523.5), Vector2(1705, 518.3), Vector2(1720, 512.5),
	Vector2(1735, 506.7), Vector2(1750, 502), Vector2(1767.5, 497.9), Vector2(1785, 494.3),
	Vector2(1802.5, 491.1), Vector2(1820, 487.9), Vector2(1837.5, 484.3), Vector2(1855, 480),
	Vector2(1871.3, 475.2), Vector2(1887.7, 469.6), Vector2(1904, 463), Vector2(1918, 454.4),
	Vector2(1932, 444.3), Vector2(1946, 438), Vector2(1958, 435.9), Vector2(1970, 435),
	Vector2(1983.5, 439.5), Vector2(1997, 448), Vector2(2013, 459.8), Vector2(2029, 474),
	Vector2(2045, 487), Vector2(2063, 501.2), Vector2(2081, 514.2), Vector2(2099, 520),
	Vector2(2115.5, 517.1), Vector2(2132, 512), Vector2(2146.5, 507.2), Vector2(2161, 501.5),
	Vector2(2175.5, 496.4), Vector2(2190, 493), Vector2(2205.5, 491), Vector2(2221, 490),
	Vector2(2239, 493.3), Vector2(2257, 500.1), Vector2(2275, 506), Vector2(2291, 509.7),
	Vector2(2307, 513.3), Vector2(2323, 515.9), Vector2(2339, 517), Vector2(2351.3, 516),
	Vector2(2363.7, 513.4), Vector2(2376, 510), Vector2(2388, 504.1), Vector2(2400, 498),
	Vector2(2418, 494), Vector2(2432, 500.7), Vector2(2446, 512), Vector2(2459, 521.8),
	Vector2(2472, 531.6), Vector2(2485, 538), Vector2(2500, 541.3), Vector2(2515, 543),
	Vector2(2531.7, 543.4), Vector2(2548.3, 543.6), Vector2(2565, 544), Vector2(2582.5, 547.2),
	Vector2(2600, 550), Vector2(2616.2, 549), Vector2(2632.5, 548),
	Vector2(2634.5, 550), Vector2(2639.5, 550), Vector2(2643.5, 553), Vector2(2646.5, 553),
	Vector2(2654.5, 557), Vector2(2669.5, 559), Vector2(2673.5, 561), Vector2(2674.5, 560),
	Vector2(2676.5, 562), Vector2(2683.5, 562), Vector2(2704.5, 567), Vector2(2706.5, 566),
	Vector2(2745.5, 575), Vector2(2799.5, 584), Vector2(2802.5, 586), Vector2(2808.5, 586),
	Vector2(2813.5, 588), Vector2(2814.5, 587), Vector2(2829.5, 591), Vector2(2836.5, 591),
	Vector2(2846.5, 587), Vector2(2858.5, 586), Vector2(2860.5, 584), Vector2(2866.5, 584),
	Vector2(2869.5, 582), Vector2(2883.5, 580), Vector2(2890.5, 577), Vector2(2892.5, 578),
	Vector2(2964.5, 560), Vector2(3010.5, 551), Vector2(3015.5, 548), Vector2(3027.5, 547),
	Vector2(3030.5, 545), Vector2(3044.5, 543), Vector2(3108.5, 527), Vector2(3132.5, 523),
	Vector2(3135.5, 521), Vector2(3171.5, 514), Vector2(3175.5, 512), Vector2(3185.5, 511),
	Vector2(3188.5, 509), Vector2(3193.5, 509), Vector2(3194.5, 511), Vector2(3201, 539),
]
const GROUND_2: PackedVector2Array = [
	## 河岸后的太湖石通道。沿红线从低处上坡，坡顶顺接右侧地面。
	Vector2(4768, 689), Vector2(4779, 687), Vector2(4790, 683), Vector2(4806.7, 674.8),
	Vector2(4823.3, 664.1), Vector2(4840, 654), Vector2(4855, 646.2), Vector2(4870, 638.8),
	Vector2(4885, 631.7), Vector2(4900, 625), Vector2(4913.3, 619.3), Vector2(4926.7, 614),
	Vector2(4940, 609), Vector2(4955.7, 603.5), Vector2(4971.4, 598.3), Vector2(4987.1, 593.3),
	Vector2(5002.9, 588.5), Vector2(5018.6, 583.7), Vector2(5034.3, 578.9), Vector2(5050, 574),
	Vector2(5065.7, 569), Vector2(5081.4, 564), Vector2(5097.1, 559.1), Vector2(5112.9, 554.1),
	Vector2(5128.6, 549.1), Vector2(5144.3, 544.1), Vector2(5160, 539), Vector2(5175.7, 533.9),
	Vector2(5191.4, 528.8), Vector2(5207.1, 523.6), Vector2(5222.9, 518.5), Vector2(5238.6, 513.3),
	Vector2(5254.3, 508.2), Vector2(5270, 503), Vector2(5285.7, 497.8), Vector2(5301.4, 492.7),
	Vector2(5317.1, 487.5), Vector2(5332.9, 482.3), Vector2(5348.6, 477.2), Vector2(5364.3, 472.1),
	Vector2(5380, 467), Vector2(5397, 461.4), Vector2(5414, 455.6), Vector2(5431, 449.8),
	Vector2(5448, 444.3), Vector2(5465, 439.3), Vector2(5482, 435), Vector2(5498.5, 431),
	Vector2(5515, 427.1), Vector2(5531.5, 424.2), Vector2(5548, 423), Vector2(5566, 423.2),
	Vector2(5584, 423.8), Vector2(5602, 424.4), Vector2(5620, 425), Vector2(5634.5, 425.5),
	Vector2(5649, 426), Vector2(5663.5, 426.5), Vector2(5678, 426.9), Vector2(5692.5, 427),
	Vector2(5706.2, 426.5), Vector2(5719.8, 425.5), Vector2(5733.5, 425),
	Vector2(6531.5, 425), Vector2(6534.5, 427), Vector2(6546, 427),
]
const GROUND_SEGMENTS: Array[PackedVector2Array] = [GROUND_0, GROUND_1, GROUND_2]

## 河中间那根倒下的梁（主体-地面 3，歇脚处）露出水面那段的上沿：从左下到右上。
const RAMP: PackedVector2Array = [
	Vector2(3842, 612), Vector2(3886.5, 575), Vector2(3905.5, 557), Vector2(3913.5, 556), Vector2(3926.5, 550), Vector2(3930.5, 550), Vector2(3944.5, 544), Vector2(3956.5, 541), Vector2(3966.5, 536), Vector2(4016.5, 520), Vector2(4026.5, 515), Vector2(4034.5, 514), Vector2(4044.5, 509), Vector2(4060.5, 505), Vector2(4062.5, 503), Vector2(4094.5, 493), Vector2(4098.5, 490), Vector2(4105.5, 489), Vector2(4144.5, 474), Vector2(4197.5, 457), Vector2(4202.5, 454), Vector2(4206.5, 454), Vector2(4222.5, 448), Vector2(4225, 449)]

## 河上的桩子（神之力下浮出）每根的上沿。
const HEAD_POST_1: PackedVector2Array = [
	Vector2(3266, 570), Vector2(3269.5, 557), Vector2(3272.5, 554), Vector2(3275.5, 555), Vector2(3278.5, 531), Vector2(3281.5, 524), Vector2(3288.5, 515), Vector2(3293.5, 511), Vector2(3303.5, 507), Vector2(3332.5, 507), Vector2(3334.5, 505), Vector2(3342.5, 507), Vector2(3370.5, 507), Vector2(3381.5, 511), Vector2(3394.5, 527), Vector2(3397.5, 539), Vector2(3398.5, 555), Vector2(3401.5, 554), Vector2(3405.5, 558), Vector2(3408, 567)]
const HEAD_POST_2: PackedVector2Array = [
	Vector2(3457, 565), Vector2(3461.5, 553), Vector2(3466.5, 553), Vector2(3467.5, 538), Vector2(3470.5, 526), Vector2(3473.5, 520), Vector2(3483.5, 509), Vector2(3494.5, 505), Vector2(3522.5, 505), Vector2(3530.5, 503), Vector2(3532.5, 505), Vector2(3561.5, 505), Vector2(3571.5, 509), Vector2(3576.5, 513), Vector2(3583.5, 522), Vector2(3586.5, 529), Vector2(3589.5, 553), Vector2(3591.5, 552), Vector2(3595.5, 555), Vector2(3599, 566)]
const HEAD_POST_3: PackedVector2Array = [
	Vector2(3650, 566), Vector2(3653.5, 553), Vector2(3656.5, 550), Vector2(3659.5, 551), Vector2(3662.5, 527), Vector2(3665.5, 520), Vector2(3673.5, 510), Vector2(3678.5, 506), Vector2(3686.5, 503), Vector2(3715.5, 503), Vector2(3718.5, 501), Vector2(3724.5, 501), Vector2(3726.5, 503), Vector2(3756.5, 503), Vector2(3760.5, 506), Vector2(3765.5, 507), Vector2(3778.5, 523), Vector2(3781.5, 535), Vector2(3782.5, 551), Vector2(3787.5, 551), Vector2(3792, 563)]
const HEAD_POST_TOPS: Array[PackedVector2Array] = [HEAD_POST_1, HEAD_POST_2, HEAD_POST_3]
## 莲花桩从左到右一级比一级低（2、3 号各下移 60 / 118px），返程从右岸低处
## 也能一级级跳上去（2026-12-18 用户定）。重新生成本文件时要保留这个下移。
const LOTUS_POST_1: PackedVector2Array = [
	Vector2(4254, 474), Vector2(4258.5, 465), Vector2(4264.5, 463), Vector2(4277.5, 467), Vector2(4279.5, 461), Vector2(4351.5, 461), Vector2(4353.5, 467), Vector2(4366.5, 463), Vector2(4370.5, 464), Vector2(4375.5, 472), Vector2(4377, 481)]
const LOTUS_POST_2: PackedVector2Array = [
	Vector2(4445, 544), Vector2(4446.5, 533), Vector2(4451.5, 523), Vector2(4456.5, 522), Vector2(4469.5, 526), Vector2(4471.5, 520), Vector2(4543.5, 520), Vector2(4545.5, 525), Vector2(4560.5, 522), Vector2(4564.5, 525), Vector2(4567.5, 531), Vector2(4569, 540)]
const LOTUS_POST_3: PackedVector2Array = [
	Vector2(4642, 599), Vector2(4643.5, 590), Vector2(4648.5, 581), Vector2(4657.5, 581), Vector2(4666.5, 584), Vector2(4668.5, 578), Vector2(4690.5, 580), Vector2(4739.5, 578), Vector2(4741.5, 584), Vector2(4750.5, 581), Vector2(4752.5, 582), Vector2(4755.5, 580), Vector2(4761.5, 583), Vector2(4766, 599)]
const LOTUS_POST_TOPS: Array[PackedVector2Array] = [LOTUS_POST_1, LOTUS_POST_2, LOTUS_POST_3]
