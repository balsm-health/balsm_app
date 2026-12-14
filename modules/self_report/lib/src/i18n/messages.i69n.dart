// ignore_for_file: unused_element, unused_field, camel_case_types, annotate_overrides, prefer_single_quotes
// GENERATED FILE, do not edit!
// dart format off
import 'package:i69n/i69n.dart' as i69n;

String get _languageCode => 'en';
String get _localeName => 'en';

class Messages implements i69n.I69nMessageBundle {
  const Messages();
  BodyMessages get body => BodyMessages(this);
  TissueMessages get tissue => TissueMessages(this);
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'body':
        return body;
      case 'tissue':
        return tissue;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class BodyMessages implements i69n.I69nMessageBundle {
  final Messages _parent;
  const BodyMessages(this._parent);
  String get head => "Head";
  String get neck => "Neck";
  String get l_shoulder => "Left shoulder";
  String get r_shoulder => "Right shoulder";
  String get chest => "Chest";
  String get l_upper_arm => "Left upper arm";
  String get r_upper_arm => "Right upper arm";
  String get abdomen => "Abdomen";
  String get l_elbow => "Left elbow";
  String get r_elbow => "Right elbow";
  String get l_forearm => "Left forearm";
  String get r_forearm => "Right forearm";
  String get pelvis => "Pelvis";
  String get l_hand => "Left hand";
  String get r_hand => "Right hand";
  String get l_thigh => "Left thigh";
  String get r_thigh => "Right thigh";
  String get l_knee => "Left knee";
  String get r_knee => "Right knee";
  String get l_shin => "Left shin";
  String get r_shin => "Right shin";
  String get l_foot => "Left foot";
  String get r_foot => "Right foot";
  String get bk_head => "Head";
  String get bk_neck => "Neck";
  String get bk_l_shoulder => "Left shoulder";
  String get bk_r_shoulder => "Right shoulder";
  String get bk_l_upper_arm => "Left upper arm";
  String get bk_r_upper_arm => "Right upper arm";
  String get bk_l_elbow => "Left elbow";
  String get bk_r_elbow => "Right elbow";
  String get bk_l_forearm => "Left forearm";
  String get bk_r_forearm => "Right forearm";
  String get bk_l_hand => "Left hand";
  String get bk_r_hand => "Right hand";
  String get bk_upper => "Upper back";
  String get bk_mid => "Mid back";
  String get bk_lower => "Lower back";
  String get bk_l_glute => "Left buttock";
  String get bk_r_glute => "Right buttock";
  String get bk_l_hamstr => "Left back thigh";
  String get bk_r_hamstr => "Right back thigh";
  String get bk_l_calf => "Left calf";
  String get bk_r_calf => "Right calf";
  String get bk_l_heel => "Left heel";
  String get bk_r_heel => "Right heel";
  String get sinuses => "Sinuses";
  String get l_eye => "Left eye";
  String get r_eye => "Right eye";
  String get l_ear => "Left ear";
  String get r_ear => "Right ear";
  String get jaw => "Jaw";
  String get bk_l_ear => "Left ear";
  String get bk_r_ear => "Right ear";
  String get heart => "Heart";
  String get l_lung => "Left lung";
  String get r_lung => "Right lung";
  String get stomach => "Stomach";
  String get liver => "Liver";
  String get intestines => "Intestines";
  String get bladder => "Bladder";
  String get l_kidney => "Left kidney";
  String get r_kidney => "Right kidney";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'head':
        return head;
      case 'neck':
        return neck;
      case 'l_shoulder':
        return l_shoulder;
      case 'r_shoulder':
        return r_shoulder;
      case 'chest':
        return chest;
      case 'l_upper_arm':
        return l_upper_arm;
      case 'r_upper_arm':
        return r_upper_arm;
      case 'abdomen':
        return abdomen;
      case 'l_elbow':
        return l_elbow;
      case 'r_elbow':
        return r_elbow;
      case 'l_forearm':
        return l_forearm;
      case 'r_forearm':
        return r_forearm;
      case 'pelvis':
        return pelvis;
      case 'l_hand':
        return l_hand;
      case 'r_hand':
        return r_hand;
      case 'l_thigh':
        return l_thigh;
      case 'r_thigh':
        return r_thigh;
      case 'l_knee':
        return l_knee;
      case 'r_knee':
        return r_knee;
      case 'l_shin':
        return l_shin;
      case 'r_shin':
        return r_shin;
      case 'l_foot':
        return l_foot;
      case 'r_foot':
        return r_foot;
      case 'bk_head':
        return bk_head;
      case 'bk_neck':
        return bk_neck;
      case 'bk_l_shoulder':
        return bk_l_shoulder;
      case 'bk_r_shoulder':
        return bk_r_shoulder;
      case 'bk_l_upper_arm':
        return bk_l_upper_arm;
      case 'bk_r_upper_arm':
        return bk_r_upper_arm;
      case 'bk_l_elbow':
        return bk_l_elbow;
      case 'bk_r_elbow':
        return bk_r_elbow;
      case 'bk_l_forearm':
        return bk_l_forearm;
      case 'bk_r_forearm':
        return bk_r_forearm;
      case 'bk_l_hand':
        return bk_l_hand;
      case 'bk_r_hand':
        return bk_r_hand;
      case 'bk_upper':
        return bk_upper;
      case 'bk_mid':
        return bk_mid;
      case 'bk_lower':
        return bk_lower;
      case 'bk_l_glute':
        return bk_l_glute;
      case 'bk_r_glute':
        return bk_r_glute;
      case 'bk_l_hamstr':
        return bk_l_hamstr;
      case 'bk_r_hamstr':
        return bk_r_hamstr;
      case 'bk_l_calf':
        return bk_l_calf;
      case 'bk_r_calf':
        return bk_r_calf;
      case 'bk_l_heel':
        return bk_l_heel;
      case 'bk_r_heel':
        return bk_r_heel;
      case 'sinuses':
        return sinuses;
      case 'l_eye':
        return l_eye;
      case 'r_eye':
        return r_eye;
      case 'l_ear':
        return l_ear;
      case 'r_ear':
        return r_ear;
      case 'jaw':
        return jaw;
      case 'bk_l_ear':
        return bk_l_ear;
      case 'bk_r_ear':
        return bk_r_ear;
      case 'heart':
        return heart;
      case 'l_lung':
        return l_lung;
      case 'r_lung':
        return r_lung;
      case 'stomach':
        return stomach;
      case 'liver':
        return liver;
      case 'intestines':
        return intestines;
      case 'bladder':
        return bladder;
      case 'l_kidney':
        return l_kidney;
      case 'r_kidney':
        return r_kidney;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}

class TissueMessages implements i69n.I69nMessageBundle {
  final Messages _parent;
  const TissueMessages(this._parent);
  String get skin => "Skin";
  String get muscle => "Muscle";
  String get bone => "Bone";
  String get joint => "Joint";
  String get tendon => "Tendon";
  String get nerve => "Nerve";
  String get organ => "Organ";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'skin':
        return skin;
      case 'muscle':
        return muscle;
      case 'bone':
        return bone;
      case 'joint':
        return joint;
      case 'tendon':
        return tendon;
      case 'nerve':
        return nerve;
      case 'organ':
        return organ;
      default:
        throw Exception('Message $key doesn\'t exist in $this');
    }
  }
}
