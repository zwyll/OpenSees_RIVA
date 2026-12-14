/* ****************************************************************** **
**    OpenSees - Open System for Earthquake Engineering Simulation    **
** ****************************************************************** */

#ifndef RIVASAND02_h
#define RIVASAND02_h

#include <NDMaterial.h>
#include <Matrix.h>
#include <Vector.h>
#include <optional>

#include "RIVASAND02Kernel.h"

class Channel;
class FEM_ObjectBroker;
class Information;
class Parameter;
class Response;

class RIVASAND02 : public NDMaterial
{
public:
    RIVASAND02(int tag, double Dr, double G0, double M, double kd, double h,
                  double m, double zeta, double eMax, double eMin,
                  double Q, double R, double nG, double rho,
                  int fixedSubsteps, double stressScale, double pMin,
                  double tangentPressureFloor, double residualPressure,
                  bool geostaticAdmission, int initialStage,
                  const Vector &initialStress,
                  bool branchReversalResearch = false,
                  int reversalType = 0,
                  std::optional<double> reversalGuard = std::nullopt,
                  std::optional<riva_ib_native::ResearchVariant> variant = std::nullopt,
                  std::optional<int> tangentType = std::nullopt);
    RIVASAND02(bool branchReversalResearch = false);
    virtual ~RIVASAND02();

    int setTrialStrain(const Vector &strain);
    int setTrialStrain(const Vector &strain, const Vector &rate);
    int setTrialStrainIncr(const Vector &strain);
    int setTrialStrainIncr(const Vector &strain, const Vector &rate);

    const Vector &getStress(void);
    const Vector &getStrain(void);
    const Matrix &getTangent(void);
    const Matrix &getInitialTangent(void);
    double getRho(void);

    int commitState(void);
    int revertToLastCommit(void);
    int revertToStart(void);

    NDMaterial *getCopy(void);
    NDMaterial *getCopy(const char *code);
    const char *getType(void) const;
    int getOrder(void) const;
    const char *getClassType(void) const override;

    int sendSelf(int commitTag, Channel &theChannel);
    int recvSelf(int commitTag, Channel &theChannel,
                 FEM_ObjectBroker &theBroker);

    Response *setResponse(const char **argv, int argc, OPS_Stream &output);
    int getResponse(int responseID, Information &materialInfo);
    int setParameter(const char **argv, int argc, Parameter &parameter);
    int updateParameter(int responseID, Information &information);
    void Print(OPS_Stream &output, int flag = 0);

    bool isValid(void) const;
    int setTangentType(int type);
    void setReversalLatch(bool on) {
        mCanReuseTrial = false;
        mReversalLatch = on && mReversalType == 1;
    }
    void setFieldBiasMeanCorrection(bool on) {
        mCanReuseTrial = false;
        mParameters.field_bias_mean_correction_enabled = on ? 1 : 0;
    }
    void setBiasReversibleVolumeEnabled(bool on) {
        mCanReuseTrial = false;
        mParameters.base.bias_reversible_volume_enabled = on ? 1 : 0;
    }

private:
    enum {
        StageParameter = 1,
        SubstepParameter = 2
    };

    void setReferenceParameters(void);
    void setMaterialParameters(double G0, double M, double kd, double h, double m,
                               double zeta, double eMax, double eMin,
                               double Q, double R, double nG);
    int activateFromCommittedStress(void);
    int beginDynamicFromCommittedState(void);
    void buildTangent(double bulk, double shear, Matrix &matrix) const;
    void updateTrialTangent(void);
    bool buildContinuumTangent(double result[6][6]) const;
    double initialVoidRatio(void) const;
    // Derived from the existing serialized flags; no additional restart state.
    int getBiasVolumeMode(void) const {
        return !mParameters.base.bias_reversible_volume_enabled ? 1 :
            (mParameters.field_bias_mean_correction_enabled ? 2 : 0);
    }
    const Vector &getStateVector(void);
    const Vector &getScalarResponse(int responseID);

    static riva_ib_native::tensor_t strainIncrementToTensor(const Vector &increment);
    static riva_ib_native::tensor_t stressToTensor(const Vector &stress);
    static void tensorToStress(riva_ib_native::tensor_t tensor, Vector &stress);
    static int restoreState(const double values[RIVA_IB_STATE_VALUE_COUNT],
                            int initialized, int geostaticAdmitted,
                            riva_ib_native::riva_ib_state_t &state);

    double mDr;
    double mG0;
    double mRho;
    double mStressScale;
    double mTangentPressureFloor;
    int mFixedSubsteps;
    int mStage;
    int mInitialStage;
    bool mValid;
    // Transient validity of the current successful nonlinear trial.
    // An exact repeat is eligible only until the next history or setting change.
    bool mCanReuseTrial = false;
    int mTangentType = 0;
    int mTangentStatus = 0;
    bool mTrialPlasticLoading = false;
    bool mCommittedPlasticLoading = false;
    bool mGeostaticAdmission;
    // Preserve the old factory/class identity independently of the selector.
    const bool mBranchReversalResearch;
    // 1: earlier strain rule; 2: branch reference; 3: host UMAT rule.
    // Types 2 and 3 are research modes without checkpoint/channel support.
    const int mReversalType;
    // Type-3 eligibility threshold. Explicit zero disables the excursion guard.
    const double mReversalGuard;
    /* Freeze one host-level reversal decision across the trial evaluations
     * belonging to a single OpenSees load step. The enabled setting is
     * serialized; the transient decision is cleared at every committed or
     * restored state. */
    bool mReversalLatch;
    bool mLatchValid;
    int mLatchedReversal;

    riva_ib_native::riva_ib_parameters_t mParameters;
    riva_ib_native::riva_material_parameters_t mMaterial;
    riva_ib_native::riva_ib_state_t mCommittedState;
    riva_ib_native::riva_ib_state_t mTrialState;

    Vector mInitialStress;
    Vector mCommittedStrain;
    Vector mTrialStrain;
    Vector mCommittedStress;
    Vector mTrialStress;
    Matrix mTangent;
    Matrix mInitialTangent;
    Vector mStateOutput;
    Vector mScalarOutput;
};

void *OPS_RIVASAND02Material(void);
void *OPS_RIVASAND02BranchReversalResearchMaterial(void);

#endif
